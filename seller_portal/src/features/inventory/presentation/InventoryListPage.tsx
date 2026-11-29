import { useId, useState, type SyntheticEvent } from 'react';
import { Link, useSearchParams } from 'react-router';
import {
  INVENTORY_PAGE_MAX,
  INVENTORY_PAGE_SIZE_MAX,
  INVENTORY_PAGE_SIZE_MIN,
  INVENTORY_SORT_OPTIONS,
  INVENTORY_STATUS_FILTERS,
  formatPaise,
  type InventoryListQuery,
  type InventorySortOption,
  type InventoryStatusFilter,
  type SellerInventoryItem,
} from '@myoon/contracts';
import { IS_FIXTURE_BUILD } from '../../../app/config';
import { useRepositories } from '../../../app/repositories';
import { formatDate, pluralise } from '../../../shared/lib/format';
import { useMediaQuery } from '../../../shared/lib/use-media-query';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { FilterDisclosure } from '../../../shared/ui/FilterDisclosure';
import { Icon } from '../../../shared/ui/Icon';
import { EmptyState, ErrorState, LoadingState } from '../../../shared/ui/States';
import {
  discountPercent,
  MODERATION_DOT,
  MODERATION_LABELS,
  MODERATION_TEXT_TONE,
} from '../../products/presentation/product-labels';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { useActiveStore } from '../../stores/active-store';
import { AvailabilitySwitch } from './AvailabilitySwitch';
import {
  formatVariantLabel,
  inventoryStatusFilterLabel,
  resolveInventoryPreviewSrc,
  stockStatusDisplay,
} from './inventory-labels';
import {
  useCategoryFilteredInventoryList,
  useInventoryCatalogMeta,
  useInventoryList,
} from './inventory-queries';
import { PriceModal } from './PriceModal';
import { StockHistoryModal } from './StockHistoryModal';
import { StockModal } from './StockModal';

export const INVENTORY_CARDS_MEDIA_QUERY = '(max-width: 1200px)';

const INVENTORY_PAGE_SIZES = [10, 20, 50, 100] as const;

const SORT_LABELS: Readonly<Record<InventorySortOption, string>> = {
  product_asc: 'Product (A–Z)',
  stock_asc: 'Stock (Low to High)',
  stock_desc: 'Stock (High to Low)',
  updated_desc: 'Recently updated',
};

const TAB_LABELS: Readonly<Record<InventoryStatusFilter, string>> = {
  all: 'All inventory',
  in_stock: 'In stock',
  low_stock: 'Low stock',
  sold_out: 'Sold out',
  unentered: 'Stock not entered',
};

interface InventoryUrlState extends InventoryListQuery {
  category: string;
}

interface VariantRun {
  readonly lead: SellerInventoryItem;
  readonly siblings: readonly SellerInventoryItem[];
  readonly totalInGroup: number;
}

/** Groups consecutive rows belonging to the same product on the current page. */
function groupConsecutiveVariants(items: readonly SellerInventoryItem[]): VariantRun[] {
  const runs: VariantRun[] = [];
  let i = 0;
  while (i < items.length) {
    const lead = items[i];
    if (lead === undefined) break;
    let end = i + 1;
    while (end < items.length && items[end]?.productId === lead.productId) {
      end += 1;
    }
    runs.push({
      lead,
      siblings: items.slice(i + 1, end),
      totalInGroup: end - i,
    });
    i = end;
  }
  return runs;
}

/** Whole number from the URL, clamped to [min, max]; anything else gives the fallback. */
function boundedInt(raw: string | null, fallback: number, min: number, max: number): number {
  if (raw === null || !/^\d+$/.test(raw)) return fallback;
  return Math.min(max, Math.max(min, Number(raw)));
}

function SellingPriceCell({ item }: { item: SellerInventoryItem }) {
  return (
    <div className="inventory-price">
      {item.pricePaise !== null ? (
        <strong className="inv-price-now num">{formatPaise(item.pricePaise)}</strong>
      ) : (
        <span className="prd-muted">Price not set</span>
      )}
      {item.pendingPrice !== null && (
        <div className="inventory-price__pending">
          <span className="inv-flag inv-flag--warn">
            <Icon name="clock" size={12} />
            <span>Price change pending review</span>
          </span>
          <span className="inventory-price__pending-amount num">
            Requested {formatPaise(item.pendingPrice.pricePaise)}
          </span>
        </div>
      )}
    </div>
  );
}

function MrpCell({ item }: { item: SellerInventoryItem }) {
  if (item.originalPricePaise === null || item.pricePaise === null || item.originalPricePaise <= item.pricePaise) {
    return <span className="prd-muted">—</span>;
  }
  const offPct = discountPercent(item.pricePaise, item.originalPricePaise);
  return (
    <span className="inv-mrp-cell num">
      <s>{formatPaise(item.originalPricePaise)}</s>
      {offPct !== null ? <span className="prd-price-off">-{String(offPct)}%</span> : null}
    </span>
  );
}

function StockDotStatus({ item }: { item: SellerInventoryItem }) {
  const display = stockStatusDisplay(item.stockStatus);
  const toneClass = display.textTone !== undefined ? `inv-status inv-status--${display.textTone}` : 'inv-status';
  return (
    <span className={toneClass}>
      <span className={`inv-dot inv-dot--${display.dot}`} aria-hidden="true" />
      <span>{display.label}</span>
    </span>
  );
}

function ProductReviewStatus({ status }: { status: SellerInventoryItem['moderationStatus'] }) {
  const dot = MODERATION_DOT[status];
  const tone = MODERATION_TEXT_TONE[status];
  const toneClass =
    tone !== undefined ? `inv-review-status inv-review-status--${tone}` : 'inv-review-status inv-review-status--muted';
  return (
    <span className={toneClass}>
      <span className={`inv-review-dot inv-review-dot--${dot}`} aria-hidden="true" />
      <span>{MODERATION_LABELS[status]}</span>
    </span>
  );
}

function InventoryPagination({
  page,
  pageSize,
  total,
  totalPages,
  onPage,
  onPageSize,
  sizeId,
}: {
  page: number;
  pageSize: number;
  total: number;
  totalPages: number;
  onPage: (next: number) => void;
  onPageSize: (size: number) => void;
  sizeId: string;
}) {
  const first = total === 0 ? 0 : (page - 1) * pageSize + 1;
  const last = Math.min(total, page * pageSize);

  return (
    <div className="prd-footer inv-footer">
      <nav className="pager" aria-label="Inventory pages">
        <p className="pager__summary" aria-live="polite">
          Showing {first}–{last} of {total}
        </p>
        {totalPages > 1 ? (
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
              {Array.from({ length: totalPages }, (_, index) => index + 1).map((n) => (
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
              disabled={page >= totalPages}
              onClick={() => {
                onPage(page + 1);
              }}
            >
              Next
            </Button>
          </div>
        ) : null}
      </nav>
      <label className="prd-filter" htmlFor={sizeId}>
        <span>Per page</span>
        <select
          id={sizeId}
          className="prd-select"
          value={pageSize}
          onChange={(event) => {
            onPageSize(Number(event.target.value));
          }}
        >
          {INVENTORY_PAGE_SIZES.map((size) => (
            <option key={size} value={size}>
              {size}
            </option>
          ))}
        </select>
      </label>
    </div>
  );
}

function InventoryStoreView() {
  const { mode, fixtureControls } = useRepositories();
  const { basePath, membership, can } = useActiveStore();
  const [searchParams, setSearchParams] = useSearchParams();

  // Dialogs keep a snapshot, but read the live row when it is in the list so a
  // conflict reload gives them the latest revision and figures.
  const [stockSnapshot, setStockSnapshot] = useState<SellerInventoryItem | null>(null);
  const [priceSnapshot, setPriceSnapshot] = useState<SellerInventoryItem | null>(null);
  const [historySnapshot, setHistorySnapshot] = useState<SellerInventoryItem | null>(null);
  const [collapsedProductIds, setCollapsedProductIds] = useState<ReadonlySet<string>>(() => new Set());

  const { categories, categoriesLoading, categoryByProductId, productCount, categoryMapReady } = useInventoryCatalogMeta();

  const search = searchParams.get('q') ?? '';
  const [searchText, setSearchText] = useState(search);
  const [prevUrlSearch, setPrevUrlSearch] = useState(search);
  if (search !== prevUrlSearch) {
    setPrevUrlSearch(search);
    setSearchText(search);
  }

  const rawStatus = searchParams.get('status');
  const status: InventoryStatusFilter =
    rawStatus === 'in_stock' || rawStatus === 'low_stock' || rawStatus === 'sold_out' || rawStatus === 'unentered'
      ? rawStatus
      : 'all';
  const rawSort = searchParams.get('sort');
  const sort: InventorySortOption =
    rawSort === 'stock_asc' || rawSort === 'stock_desc' || rawSort === 'updated_desc' ? rawSort : 'product_asc';
  const rawCategory = searchParams.get('category') ?? 'all';
  const validCategoryIds = new Set(categories.map((c) => c.id));
  const category = rawCategory !== 'all' && (validCategoryIds.size === 0 || validCategoryIds.has(rawCategory)) ? rawCategory : 'all';
  const selectedCategoryName = category !== 'all' ? (categories.find((c) => c.id === category)?.name ?? null) : null;

  const page = boundedInt(searchParams.get('page'), 1, 1, INVENTORY_PAGE_MAX);
  const pageSize = boundedInt(searchParams.get('pageSize'), 20, INVENTORY_PAGE_SIZE_MIN, INVENTORY_PAGE_SIZE_MAX);

  const query: InventoryUrlState = { search, status, sort, page, pageSize, category };
  const serverList = useInventoryList({ search, status, sort, page, pageSize }, selectedCategoryName === null);
  const categoryList = useCategoryFilteredInventoryList(
    { search, status, sort },
    selectedCategoryName,
    categoryByProductId,
    categoryMapReady,
  );

  const data = selectedCategoryName !== null ? categoryList.data : serverList.data;
  const isLoading =
    selectedCategoryName !== null ? !categoryMapReady || categoryList.isLoading : serverList.isLoading;
  const error = selectedCategoryName !== null ? categoryList.error : serverList.error;
  const isFetching = selectedCategoryName !== null ? categoryList.isFetching : serverList.isFetching;

  const activeItems =
    selectedCategoryName !== null
      ? (data?.items ?? []).slice((page - 1) * pageSize, page * pageSize)
      : (data?.items ?? []);
  const totalCount = data?.totalCount ?? 0;
  const totalPages = Math.max(1, Math.ceil(totalCount / pageSize));
  const totalStoreVariants =
    data !== undefined ? data.inStockCount + data.lowStockCount + data.soldOutCount + data.unenteredCount : null;

  const liveRow = (snapshot: SellerInventoryItem | null) =>
    snapshot === null ? null : (activeItems.find((row) => row.variantId === snapshot.variantId) ?? data?.items.find((row) => row.variantId === snapshot.variantId) ?? snapshot);
  const activeStockItem = liveRow(stockSnapshot);
  const activePriceItem = liveRow(priceSnapshot);
  const activeHistoryItem = liveRow(historySnapshot);

  const isStoreSuspended = membership.storeStatus === 'suspended';
  const isStorePending = membership.storeStatus === 'pending' || membership.storeStatus === 'draft';
  const canAdjustStock = can('stock.adjust');
  const canManageOffers = can('offers.price_and_activation');
  const isStaff = membership.role === 'staff';
  const compact = useMediaQuery(INVENTORY_CARDS_MEDIA_QUERY);
  const showSampleBanner = IS_FIXTURE_BUILD && mode === 'fixtures';

  const ids = {
    search: useId(),
    category: useId(),
    status: useId(),
    sort: useId(),
    size: useId(),
  };

  function updateQuery(updates: Record<string, string | undefined>) {
    const next = new URLSearchParams(searchParams);
    for (const [key, val] of Object.entries(updates)) {
      if (
        !val ||
        (key === 'status' && val === 'all') ||
        (key === 'category' && val === 'all') ||
        (key === 'sort' && val === 'product_asc') ||
        (key === 'page' && val === '1') ||
        (key === 'pageSize' && val === '20')
      ) {
        next.delete(key);
      } else {
        next.set(key, val);
      }
    }
    if ('q' in updates || 'status' in updates || 'sort' in updates || 'category' in updates || 'pageSize' in updates) {
      if (!('page' in updates)) next.delete('page');
    }
    setSearchParams(next);
  }

  function clearFilters() {
    setSearchText('');
    updateQuery({ q: '', status: 'all', category: 'all', page: '1' });
    // The reset control unmounts once nothing is filtered; keep focus on the always-visible search box.
    document.getElementById(ids.search)?.focus();
  }

  function refreshAll() {
    if (selectedCategoryName !== null) void categoryList.refetch();
    else void serverList.refetch();
  }

  function toggleProductGroup(productId: string) {
    setCollapsedProductIds((prev) => {
      const next = new Set(prev);
      if (next.has(productId)) next.delete(productId);
      else next.add(productId);
      return next;
    });
  }

  function countForTab(tab: InventoryStatusFilter): number | undefined {
    if (data === undefined) return undefined;
    switch (tab) {
      case 'all':
        return totalStoreVariants ?? 0;
      case 'in_stock':
        return data.inStockCount;
      case 'low_stock':
        return data.lowStockCount;
      case 'sold_out':
        return data.soldOutCount;
      case 'unentered':
        return data.unenteredCount;
    }
  }

  const filtered = query.search !== '' || query.status !== 'all' || query.category !== 'all';
  const pageBeyondEnd = data !== undefined && data.totalCount > 0 && activeItems.length === 0;
  const runs = groupConsecutiveVariants(activeItems);

  const summaryParts: string[] = [];
  if (totalStoreVariants !== null) summaryParts.push(pluralise(totalStoreVariants, 'variant'));
  if (productCount !== null) summaryParts.push(pluralise(productCount, 'product'));

  return (
    <div className="inv">
      <div className="prd-action-strip inv-top-header">
        <header className="inv-heading">
          <h1 className="topbar__title">Inventory &amp; pricing</h1>
          <p className="topbar__line">Manage stock availability and selling prices for your products.</p>
          <p className="prd-action-strip__summary">
            {summaryParts.length > 0 ? `${summaryParts.join(' across ')} · Variants & offer pricing` : `Inventory & pricing for ${membership.storeName}`}
          </p>
        </header>
        <div className="prd-action-strip__btns">
          <ButtonLink to={`${basePath}/products`} variant="secondary" size="sm">
            Manage products
          </ButtonLink>
        </div>
      </div>

      {isStoreSuspended && (
        <div className="notice notice--warn" role="status">
          <Icon name="lock" size={18} />
          <p>
            <strong>Store suspended:</strong> Inventory counts, pricing, and availability are in read-only mode while
            this store is suspended.
          </p>
        </div>
      )}

      {isStaff && !isStoreSuspended && (
        <div className="notice" role="status">
          <Icon name="lock" size={18} />
          <p>
            <strong>Staff access:</strong> You can view stock counts and submit adjustments with a reason. Changing prices
            and toggling listing availability require an Owner or Manager role.
          </p>
        </div>
      )}

      {isStorePending && !isStoreSuspended && !isStaff && (
        <div className="notice" role="note">
          <Icon name="info" size={18} />
          <p>
            <strong>Store pending approval:</strong> You can enter stock counts and prepare prices now. Products can be
            listed to customers after MYOON approves {membership.storeName}.
          </p>
        </div>
      )}

      {showSampleBanner ? (
        <p className="sim-note">
          <Icon name="flask" size={16} />
          <span>
            <strong>Synthetic Fixtures:</strong> Inventory adjustments, prices, and listing switches are simulated
            in-memory. No real updates are dispatched to hosted Supabase.
          </span>
        </p>
      ) : null}

      <section className="prd-kpis inv-kpis kpi-strip" aria-label="Inventory summary">
        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon" aria-hidden="true">
            <Icon name="inventory" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Total variants</p>
            <p className="prd-kpi__value kpi-strip__value num">{totalStoreVariants !== null ? totalStoreVariants : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">
              {productCount !== null ? `Across ${pluralise(productCount, 'product')}` : 'All trackable options'}
            </p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon" aria-hidden="true">
            <Icon name="check" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">In stock</p>
            <p className="prd-kpi__value kpi-strip__value num">{data !== undefined ? data.inStockCount : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">Variants with &gt; 3 units</p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon kpi-strip__icon--warn" aria-hidden="true">
            <Icon name="clock" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Low stock (≤3)</p>
            <p className={`prd-kpi__value kpi-strip__value num${(data?.lowStockCount ?? 0) > 0 ? ' kpi-strip__value--warn' : ''}`}>{data !== undefined ? data.lowStockCount : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">Variants with 1–3 units</p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon kpi-strip__icon--danger" aria-hidden="true">
            <Icon name="alert" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Sold out</p>
            <p className={`prd-kpi__value kpi-strip__value num${(data?.soldOutCount ?? 0) > 0 ? ' kpi-strip__value--danger' : ''}`}>{data !== undefined ? data.soldOutCount : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">Variants at 0 units</p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon" aria-hidden="true">
            <Icon name="info" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Stock not entered</p>
            <p className="prd-kpi__value kpi-strip__value num stat-tile__value--muted">{data !== undefined ? data.unenteredCount : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">Variants awaiting count</p>
          </div>
        </article>
      </section>

      <section className="prd-card prd-panel" aria-label="Manage store inventory and pricing">
        <div className="prd-tabs" role="group" aria-label="Inventory status tabs">
          {INVENTORY_STATUS_FILTERS.map((tab) => {
            const active = query.status === tab;
            const count = countForTab(tab);
            return (
              <button
                key={tab}
                type="button"
                className={active ? 'prd-tab prd-tab--active' : 'prd-tab'}
                aria-pressed={active}
                onClick={() => {
                  updateQuery({ status: tab });
                }}
              >
                <span>{TAB_LABELS[tab]}</span>
                {count !== undefined ? <span className="prd-tab__count num">{count}</span> : null}
              </button>
            );
          })}
        </div>

        <div className="prd-toolbar">
          <form
            className="prd-search"
            role="search"
            onSubmit={(event: SyntheticEvent<HTMLFormElement>) => {
              event.preventDefault();
              updateQuery({ q: searchText.trim() });
            }}
          >
            <label htmlFor={ids.search} className="visually-hidden">
              Search inventory
            </label>
            <div className="prd-search__box">
              <span className="prd-search__icon" aria-hidden="true">
                <Icon name="search" size={16} />
              </span>
              <input
                id={ids.search}
                type="search"
                className="prd-search__input"
                placeholder="Search product, variant, or SKU…"
                value={searchText}
                maxLength={160}
                onChange={(event) => {
                  setSearchText(event.target.value);
                }}
                aria-label="Search inventory"
              />
              {searchText !== '' ? (
                <button
                  type="button"
                  className="prd-search__clear"
                  aria-label="Clear search text"
                  onClick={() => {
                    setSearchText('');
                    if (query.search !== '') updateQuery({ q: '' });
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
            activeCount={[query.category !== 'all', query.status !== 'all', query.sort !== 'product_asc'].filter(Boolean).length}
          >
            <label className="prd-filter" htmlFor={ids.category}>
              <span>Category</span>
              <select
                id={ids.category}
                className="prd-select"
                value={query.category}
                disabled={categoriesLoading}
                onChange={(event) => {
                  updateQuery({ category: event.target.value });
                }}
              >
                <option value="all">All categories</option>
                {categories.map((cat) => (
                  <option key={cat.id} value={cat.id}>
                    {cat.name}
                  </option>
                ))}
              </select>
            </label>

            <label className="prd-filter" htmlFor={ids.status}>
              <span>Stock</span>
              <select
                id={ids.status}
                className="prd-select"
                value={query.status}
                aria-label="Filter by stock status"
                onChange={(event) => {
                  updateQuery({ status: event.target.value });
                }}
              >
                {INVENTORY_STATUS_FILTERS.map((opt) => (
                  <option key={opt} value={opt}>
                    {inventoryStatusFilterLabel(opt)}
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
                aria-label="Sort inventory"
                onChange={(event) => {
                  updateQuery({ sort: event.target.value });
                }}
              >
                {INVENTORY_SORT_OPTIONS.map((opt) => (
                  <option key={opt} value={opt}>
                    {SORT_LABELS[opt]}
                  </option>
                ))}
              </select>
            </label>

            <button
              type="button"
              className="prd-refresh-btn"
              aria-label="Refresh inventory"
              title="Refresh inventory"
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
                  updateQuery({ q: '' });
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
                  updateQuery({ category: 'all' });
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
                  updateQuery({ status: 'all' });
                }}
              >
                Stock: {inventoryStatusFilterLabel(query.status)} ×
              </button>
            ) : null}
            <button type="button" className="prd-chip prd-chip--reset" onClick={clearFilters}>
              Reset filters
            </button>
          </div>
        ) : null}

        <div className="prd-results">
          {isLoading ? (
            <LoadingState label="Loading inventory…" lines={6} />
          ) : error ? (
            <ErrorState error={error} onRetry={refreshAll} />
          ) : pageBeyondEnd ? (
            <EmptyState
              title="This page is empty"
              detail={`There are ${String(data.totalCount)} matching variants, but not on page ${String(page)}.`}
              actions={
                <Button
                  variant="secondary"
                  onClick={() => {
                    updateQuery({ page: '1' });
                  }}
                >
                  Go to page 1
                </Button>
              }
            />
          ) : totalStoreVariants === 0 && !filtered ? (
            <EmptyState
              icon="inventory"
              title="No inventory items yet"
              detail="Add products to your store catalog to track variant stock levels and customer pricing."
              actions={
                <ButtonLink to={`${basePath}/products`} variant="secondary">
                  Manage products
                </ButtonLink>
              }
            />
          ) : activeItems.length === 0 ? (
            <EmptyState
              icon="search"
              title="No inventory matches"
              detail="Try adjusting your search terms, category, or stock filters to view variants."
              actions={
                filtered ? (
                  <Button variant="secondary" onClick={clearFilters}>
                    Reset filters
                  </Button>
                ) : undefined
              }
            />
          ) : compact ? (
            <div className="inventory-cards" role="list" aria-label="Inventory items">
              {activeItems.map((item) => {
                const categoryLabel = categoryByProductId.get(item.productId) ?? null;
                const previewSrc = resolveInventoryPreviewSrc(item, fixtureControls?.getDemoThumbnail);
                const offPct =
                  item.originalPricePaise !== null && item.pricePaise !== null && item.originalPricePaise > item.pricePaise
                    ? discountPercent(item.pricePaise, item.originalPricePaise)
                    : null;

                return (
                  <article key={item.variantId} className="inventory-card prd-mobile-card" role="listitem">
                    <div className="prd-mobile-card__head">
                      <div className="prd-prod">
                        <ProductThumb image={item.thumbnail} name={item.productName} size="md" previewSrc={previewSrc} />
                        <div className="prd-prod__text">
                          <Link to={`${basePath}/products/${item.productId}`} className="prd-name">
                            {item.productName}
                          </Link>
                          <span className="prd-sub">
                            {[
                              formatVariantLabel(item.sizeLabel, item.colorName),
                              categoryLabel,
                              item.sku ? `SKU ${item.sku}` : null,
                            ]
                              .filter(Boolean)
                              .join(' · ')}
                          </span>
                          <ProductReviewStatus status={item.moderationStatus} />
                        </div>
                      </div>
                      <StockDotStatus item={item} />
                    </div>

                    <dl className="prd-mobile-card__facts">
                      <div>
                        <dt>Stock</dt>
                        <dd className="num">
                          <strong>{item.stockQuantity !== null ? `${String(item.stockQuantity)} units` : 'Not entered'}</strong>
                        </dd>
                      </div>
                      <div>
                        <dt>Price / MRP</dt>
                        <dd>
                          <SellingPriceCell item={item} />
                          {item.originalPricePaise !== null &&
                          item.pricePaise !== null &&
                          item.originalPricePaise > item.pricePaise ? (
                            <span className="inv-mrp-inline num">
                              <s>{formatPaise(item.originalPricePaise)}</s>
                              {offPct !== null ? <span className="prd-price-off">-{String(offPct)}%</span> : null}
                            </span>
                          ) : null}
                        </dd>
                      </div>
                      <div>
                        <dt>Customer visibility</dt>
                        <dd>
                          <AvailabilitySwitch item={item} canManage={canManageOffers} storeStatus={membership.storeStatus} />
                        </dd>
                      </div>
                      <div>
                        <dt>Updated</dt>
                        <dd className="prd-updated">
                          <time dateTime={item.updatedAt}>{formatDate(item.updatedAt)}</time>
                        </dd>
                      </div>
                    </dl>

                    <div className="inventory-card__actions">
                      <Button
                        variant="ghost"
                        size="sm"
                        aria-label={`View stock history for ${item.productName}, ${formatVariantLabel(item.sizeLabel, item.colorName)}`}
                        onClick={() => {
                          setHistorySnapshot(item);
                        }}
                      >
                        History
                      </Button>
                      <div className="inv-card-action-group">
                        <Button
                          variant="ghost"
                          size="sm"
                          disabled={!canManageOffers || isStoreSuspended}
                          onClick={() => {
                            setPriceSnapshot(item);
                          }}
                          title={!canManageOffers ? 'Requires Owner or Manager role' : undefined}
                        >
                          Edit price
                        </Button>
                        <Button
                          variant="secondary"
                          size="sm"
                          disabled={!canAdjustStock || isStoreSuspended}
                          onClick={() => {
                            setStockSnapshot(item);
                          }}
                        >
                          Adjust stock
                        </Button>
                      </div>
                    </div>
                  </article>
                );
              })}
            </div>
          ) : (
            <div className="inv-table-wrap">
              <table className="inv-table" aria-label="Inventory items">
                <thead>
                  <tr>
                    <th scope="col">Product</th>
                    <th scope="col">Variant</th>
                    <th scope="col">SKU</th>
                    <th scope="col" className="inv-num">
                      Stock
                    </th>
                    <th scope="col" className="inv-num">
                      Selling price
                    </th>
                    <th scope="col" className="inv-num">
                      MRP
                    </th>
                    <th scope="col">Availability</th>
                    <th scope="col" className="inv-col-act">
                      Actions
                    </th>
                  </tr>
                </thead>
                <tbody>
                  {runs.map((run) => {
                    const { lead, siblings, totalInGroup } = run;
                    const isGroup = totalInGroup > 1;
                    const isCollapsed = isGroup && collapsedProductIds.has(lead.productId);
                    const leadCategory = categoryByProductId.get(lead.productId) ?? null;
                    const leadPreview = resolveInventoryPreviewSrc(lead, fixtureControls?.getDemoThumbnail);
                    const allGroupItems = [lead, ...siblings];

                    if (isCollapsed) {
                      const collapsedVariantSummary = allGroupItems
                        .map((row) => {
                          const label = formatVariantLabel(row.sizeLabel, row.colorName);
                          return `${label} (${row.stockQuantity !== null ? String(row.stockQuantity) : '—'})`;
                        })
                        .join(' · ');
                      const firstSku = allGroupItems.find((r) => r.sku !== null)?.sku ?? null;

                      return (
                        <tr key={lead.productId} className="inv-row--collapsed">
                          <td>
                            <div className="prd-prod">
                              <ProductThumb image={lead.thumbnail} name={lead.productName} size="sm" previewSrc={leadPreview} />
                              <div className="prd-prod__text">
                                <div className="prd-prod__title-row">
                                  <Link to={`${basePath}/products/${lead.productId}`} className="prd-name">
                                    {lead.productName}
                                  </Link>
                                </div>
                                <div className="inv-prod-meta">
                                  {leadCategory !== null ? (
                                    <>
                                      <span className="prd-sub">{leadCategory}</span>
                                      <span className="inv-meta-sep" aria-hidden="true">
                                        ·
                                      </span>
                                    </>
                                  ) : null}
                                  <ProductReviewStatus status={lead.moderationStatus} />
                                </div>
                                <button
                                  type="button"
                                  className="inv-group-toggle"
                                  aria-expanded={false}
                                  onClick={() => {
                                    toggleProductGroup(lead.productId);
                                  }}
                                >
                                  <Icon name="chevronRight" size={14} />
                                  <span>Expand {totalInGroup} options</span>
                                </button>
                              </div>
                            </div>
                          </td>
                          <td>
                            <span className="inv-collapsed-meta">
                              <strong>{pluralise(totalInGroup, 'option')} collapsed</strong>
                              <span className="prd-sub">{collapsedVariantSummary}</span>
                            </span>
                          </td>
                          <td className="inv-sku-cell">
                            <code>{firstSku !== null ? `${firstSku} +${String(totalInGroup - 1)}` : '—'}</code>
                          </td>
                          <td className="inv-num">
                            <span className="prd-muted">Per option</span>
                          </td>
                          <td className="inv-num">
                            <SellingPriceCell item={lead} />
                          </td>
                          <td className="inv-num">
                            <MrpCell item={lead} />
                          </td>
                          <td>
                            <AvailabilitySwitch
                              item={lead}
                              canManage={canManageOffers}
                              storeStatus={membership.storeStatus}
                            />
                          </td>
                          <td className="inv-col-act">
                            <div className="inv-actions-cell">
                              <Button
                                variant="secondary"
                                size="sm"
                                onClick={() => {
                                  toggleProductGroup(lead.productId);
                                }}
                              >
                                Expand variants
                              </Button>
                              <Button
                                variant="ghost"
                                size="sm"
                                disabled={!canManageOffers || isStoreSuspended}
                                onClick={() => {
                                  setPriceSnapshot(lead);
                                }}
                                title={!canManageOffers ? 'Requires Owner or Manager role' : undefined}
                              >
                                Edit price
                              </Button>
                            </div>
                          </td>
                        </tr>
                      );
                    }

                    return allGroupItems.map((item, idx) => {
                      const isChild = idx > 0;
                      const previewSrc = resolveInventoryPreviewSrc(item, fixtureControls?.getDemoThumbnail);
                      const categoryLabel = categoryByProductId.get(item.productId) ?? null;
                      return (
                        <tr key={item.variantId} className={isChild ? 'inv-row--child' : undefined}>
                          <td>
                            {!isChild ? (
                              <div className="prd-prod">
                                <ProductThumb image={item.thumbnail} name={item.productName} size="sm" previewSrc={previewSrc} />
                                <div className="prd-prod__text">
                                  <div className="prd-prod__title-row">
                                    <Link to={`${basePath}/products/${item.productId}`} className="prd-name">
                                      {item.productName}
                                    </Link>
                                  </div>
                                  <div className="inv-prod-meta">
                                    {categoryLabel !== null ? (
                                      <>
                                        <span className="prd-sub">{categoryLabel}</span>
                                        <span className="inv-meta-sep" aria-hidden="true">
                                          ·
                                        </span>
                                      </>
                                    ) : null}
                                    <ProductReviewStatus status={item.moderationStatus} />
                                  </div>
                                  {isGroup ? (
                                    <button
                                      type="button"
                                      className="inv-group-toggle"
                                      aria-expanded={true}
                                      onClick={() => {
                                        toggleProductGroup(item.productId);
                                      }}
                                    >
                                      <Icon name="chevronDown" size={14} />
                                      <span>Collapse {totalInGroup} options</span>
                                    </button>
                                  ) : null}
                                </div>
                              </div>
                            ) : (
                              <div className="inv-child-prod">
                                <span className="inv-child-prod__branch" aria-hidden="true" />
                                <span className="prd-sub">{item.productName}</span>
                              </div>
                            )}
                          </td>
                          <td>
                            <span className="inv-variant-text">{formatVariantLabel(item.sizeLabel, item.colorName)}</span>
                          </td>
                          <td className="inv-sku-cell">
                            <code>{item.sku ?? '—'}</code>
                          </td>
                          <td className="inv-num">
                            {item.stockQuantity !== null ? (
                              <strong className="inv-stock-count">{item.stockQuantity}</strong>
                            ) : (
                              <span className="prd-muted">—</span>
                            )}
                          </td>
                          <td className="inv-num">
                            <SellingPriceCell item={item} />
                          </td>
                          <td className="inv-num">
                            <MrpCell item={item} />
                          </td>
                          <td>
                            <div className="inv-avail-cell">
                              <StockDotStatus item={item} />
                              <AvailabilitySwitch
                                item={item}
                                canManage={canManageOffers}
                                storeStatus={membership.storeStatus}
                              />
                            </div>
                          </td>
                          <td className="inv-col-act">
                            <div className="inv-actions-cell">
                              <Button
                                variant="secondary"
                                size="sm"
                                disabled={!canAdjustStock || isStoreSuspended}
                                onClick={() => {
                                  setStockSnapshot(item);
                                }}
                              >
                                Adjust stock
                              </Button>
                              <Button
                                variant="ghost"
                                size="sm"
                                disabled={!canManageOffers || isStoreSuspended}
                                onClick={() => {
                                  setPriceSnapshot(item);
                                }}
                                title={!canManageOffers ? 'Requires Owner or Manager role' : undefined}
                              >
                                Edit price
                              </Button>
                              <button
                                type="button"
                                className="inv-history-btn"
                                aria-label={`View stock history for ${item.productName}, ${formatVariantLabel(item.sizeLabel, item.colorName)}`}
                                title="Stock adjustment history"
                                onClick={() => {
                                  setHistorySnapshot(item);
                                }}
                              >
                                <Icon name="clock" size={15} />
                              </button>
                            </div>
                          </td>
                        </tr>
                      );
                    });
                  })}
                </tbody>
              </table>
            </div>
          )}
        </div>

        {totalCount > 0 ? (
          <InventoryPagination
            page={page}
            pageSize={pageSize}
            total={totalCount}
            totalPages={totalPages}
            onPage={(nextPage) => {
              updateQuery({ page: String(nextPage) });
            }}
            onPageSize={(nextSize) => {
              updateQuery({ pageSize: String(nextSize), page: '1' });
            }}
            sizeId={ids.size}
          />
        ) : null}
      </section>

      {activeStockItem !== null && (
        <StockModal
          item={activeStockItem}
          previewSrc={resolveInventoryPreviewSrc(activeStockItem, fixtureControls?.getDemoThumbnail)}
          onClose={() => {
            setStockSnapshot(null);
          }}
        />
      )}

      {activePriceItem !== null && (
        <PriceModal
          item={activePriceItem}
          previewSrc={resolveInventoryPreviewSrc(activePriceItem, fixtureControls?.getDemoThumbnail)}
          onClose={() => {
            setPriceSnapshot(null);
          }}
        />
      )}

      {activeHistoryItem !== null && (
        <StockHistoryModal
          item={activeHistoryItem}
          previewSrc={resolveInventoryPreviewSrc(activeHistoryItem, fixtureControls?.getDemoThumbnail)}
          onClose={() => {
            setHistorySnapshot(null);
          }}
        />
      )}
    </div>
  );
}

export function InventoryListPage() {
  const { membership } = useActiveStore();
  return <InventoryStoreView key={membership.storeId} />;
}
