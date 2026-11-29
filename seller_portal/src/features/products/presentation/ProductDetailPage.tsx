import { useState } from 'react';
import { Link, useLocation, useParams } from 'react-router';
import {
  SIZE_GUIDE_TEMPLATES,
  contentEditMode,
  formatPaise,
  isRepositoryError,
  productSizeLabels,
  submissionIssues,
  toCustomerSizeGuide,
  variantLabel,
  type ProductVariant,
  type SellerProductDetail,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { formatDateTime } from '../../../shared/lib/format';
import { Badge } from '../../../shared/ui/Badge';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { DataTable, type Column } from '../../../shared/ui/DataTable';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { ErrorState, LoadingState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { getLocalImagePreview } from '../local-image-previews';
import {
  newRequestId,
  useCancelChangeRequest,
  useCategories,
  useProduct,
  useSubmitProduct,
  useToggleProductListing,
} from '../product-queries';
import { useCatalogAccess } from './catalog-access';
import { CatalogAccessNotice, HsnVerifiedStatus, SimulatedModerationNote } from './CatalogNotices';
import { ModerationBanner, ProductNotFound } from './ModerationBanner';
import { ProductActionDialog } from './ProductActionDialog';
import { ProductThumb } from './ProductThumb';
import { SizeGuidePreview } from './SizeGuidePreview';
import { templateOfCategory } from '../product-form';
import {
  CHANGE_FIELD_LABELS,
  MODERATION_DOT,
  MODERATION_LABELS,
  MODERATION_TEXT_TONE,
  PLACEHOLDER_TONES,
  discountPercent,
  listingLabel,
  stockLabel,
} from './product-labels';

const VARIANT_COLUMNS: readonly Column<ProductVariant>[] = [
  { key: 'option', header: 'Option', primary: true, render: (v) => variantLabel(v) },
  { key: 'sku', header: 'SKU', render: (v) => v.sku ?? <span className="muted">Not set</span> },
  {
    key: 'stock',
    header: 'Stock',
    numeric: true,
    render: (v) =>
      v.stockQuantity === null ? <Badge tone="warn">Not entered</Badge> : v.stockQuantity === 0 ? <Badge tone="danger">Sold out</Badge> : v.stockQuantity,
  },
];

function SubmitChecklist({ product }: { product: SellerProductDetail }) {
  const submit = useSubmitProduct();
  const categories = useCategories();
  const issues = submissionIssues(
    product.content,
    product.offer,
    categories.data === undefined ? {} : { sizeGuideTemplate: templateOfCategory(categories.data, product.content.categoryId ?? '') },
  );
  // MYOON returned this product: "everything is filled in" read as "ready", so point at the review note.
  const returned = product.moderation.status === 'rejected';
  return (
    <Panel title={returned ? 'Ready to resubmit?' : 'Ready for review?'}>
      {issues.length === 0 ? (
        <p>
          {returned
            ? 'All required details are filled in. Resolve the points in MYOON’s review note before you submit again.'
            : 'Everything MYOON needs is filled in.'}
        </p>
      ) : (
        <>
          <p>Before you can submit, finish these:</p>
          <ul className="checklist">
            {issues.map((issue) => (
              <li key={`${issue.path}:${issue.message}`}>{issue.message}</li>
            ))}
          </ul>
        </>
      )}
      {submit.isError ? (
        <div className="notice notice--warn" role="alert" style={{ marginTop: 12 }}>
          <Icon name="alert" size={18} />
          <p>{isRepositoryError(submit.error) ? submit.error.message : 'The product could not be submitted. Try again.'}</p>
        </div>
      ) : null}
      <div className="row-actions">
        <Button
          disabled={issues.length > 0 || submit.isPending}
          onClick={() => {
            submit.mutate({ product, requestId: newRequestId() });
          }}
        >
          {submit.isPending ? 'Submitting…' : 'Submit for review'}
        </Button>
      </div>
    </Panel>
  );
}

const UNIT_NAMES = { in: 'inches', cm: 'centimetres' } as const;

/** Read-only: the chart customers see now (the approved content), as the Customer App draws it. */
function SizeGuidePanel({ product }: { product: SellerProductDetail }) {
  const categories = useCategories();
  const { content } = product;
  const templateId = categories.data === undefined ? null : templateOfCategory(categories.data, content.categoryId ?? '');
  const sizes = productSizeLabels(content);
  const guide = content.sizeGuide;
  const usesSizes = templateId !== null && SIZE_GUIDE_TEMPLATES[templateId].layout === 'sizes';
  if (guide === null && (templateId === null || (usesSizes && sizes.length === 0))) return null;
  const chart = toCustomerSizeGuide(guide, sizes);
  const pendingGuideChange = product.changeRequest?.status === 'pending' && product.changeRequest.changedFields.includes('sizeGuide');
  return (
    <Panel title="Size guide" className="sg-panel">
      {guide !== null && guide.status === 'chart' ? (
        <p className="prd-sub">
          {guide.basis === 'garment' ? 'Garment measurements' : 'Body measurements'} in {UNIT_NAMES[guide.unit]}
          {guide.source !== '' ? ` · ${guide.source}` : ''}
        </p>
      ) : (
        <p className="prd-sub">No size guide yet. Customers see “Size guide not available yet”.</p>
      )}
      {pendingGuideChange ? <p className="field__hint">A size-guide change is waiting for MYOON review. Customers see this version until it is approved.</p> : null}
      <SizeGuidePreview chart={chart} caption="What customers see in the app" />
    </Panel>
  );
}

function ChangeRequestPanel({ product, canManage }: { product: SellerProductDetail; canManage: boolean }) {
  const cancel = useCancelChangeRequest();
  const request = product.changeRequest;
  if (request === null) return null;
  return (
    <Panel title="Change request in review" aside={<Badge tone="warn">Waiting for MYOON</Badge>}>
      <p>
        You asked to change {request.changedFields.map((f) => CHANGE_FIELD_LABELS[f].toLowerCase()).join(', ')} on{' '}
        {formatDateTime(request.submittedAt)}. Customers see the version below until MYOON approves it.
      </p>
      {cancel.isError ? (
        <p className="field__error" role="alert">
          {isRepositoryError(cancel.error) ? cancel.error.message : 'The request could not be withdrawn.'}
        </p>
      ) : null}
      {canManage ? (
        <div className="row-actions">
          <Button
            variant="secondary"
            disabled={cancel.isPending}
            onClick={() => {
              cancel.mutate({ product, requestId: newRequestId() });
            }}
          >
            Withdraw change request
          </Button>
        </div>
      ) : null}
    </Panel>
  );
}

function GalleryCard({
  product,
  demoThumb,
}: {
  product: SellerProductDetail;
  demoThumb: string | null;
}) {
  const [selectedIndex, setSelectedIndex] = useState(0);
  const images = product.content.images;
  const activeIndex = selectedIndex < images.length ? selectedIndex : 0;
  const active = images[activeIndex] ?? null;

  const previewUrlFor = (index: number) => {
    const img = images[index];
    if (img === undefined) return null;
    if (img.kind === 'published') return img.url;
    return getLocalImagePreview(img.id) ?? (index === 0 ? demoThumb : null);
  };

  const activeSrc = previewUrlFor(activeIndex);

  return (
    <Panel title="Photos" aside={images.length > 0 ? <span className="prd-sub">{String(images.length)} of 8 slots</span> : undefined}>
      {images.length === 0 ? (
        <p className="muted">No photos yet.</p>
      ) : (
        <div className="prd-gallery">
          <div className="prd-gallery__stage">
            {activeSrc !== null ? (
              <img src={activeSrc} alt={active?.altText ?? product.content.name} className="prd-gallery__hero-img" />
            ) : (
              <div
                className="prd-gallery__hero-tile"
                style={{ backgroundColor: PLACEHOLDER_TONES[active?.kind === 'placeholder' ? active.tone : 0] }}
                role="img"
                aria-label={active?.altText ?? product.content.name}
              >
                <span aria-hidden="true">{product.content.name.slice(0, 1).toUpperCase()}</span>
              </div>
            )}
            <div className="prd-gallery__caption">
              <span className="prd-gallery__tag">
                {activeIndex === 0 ? 'Cover photo' : `Viewing photo ${String(activeIndex + 1)} of ${String(images.length)}`}
              </span>
              <span className="prd-sub">{active?.altText ?? 'No description entered'}</span>
            </div>
          </div>

          <ul className="photo-strip prd-gallery__strip" aria-label="Product photo thumbnails">
            {images.map((image, index) => (
              <li key={image.id}>
                <button
                  type="button"
                  className={index === activeIndex ? 'prd-gallery__thumb-btn is-selected' : 'prd-gallery__thumb-btn'}
                  aria-pressed={index === activeIndex}
                  onClick={() => {
                    setSelectedIndex(index);
                  }}
                >
                  <span aria-hidden="true">
                    <ProductThumb
                      image={image}
                      name={product.content.name}
                      size="lg"
                      previewSrc={previewUrlFor(index)}
                    />
                  </span>
                  <span className="muted">{index === 0 ? 'Cover' : `Photo ${String(index + 1)}`}</span>
                </button>
              </li>
            ))}
          </ul>
        </div>
      )}
    </Panel>
  );
}

export function ProductDetailPage() {
  const { fixtureControls } = useRepositories();
  const { basePath, membership, can } = useActiveStore();
  const access = useCatalogAccess();
  const { productId = '' } = useParams();
  const location = useLocation();
  const query = useProduct(productId);
  const toggleListing = useToggleProductListing();
  const productsPath = `${basePath}/products`;
  const [confirmListing, setConfirmListing] = useState<{ nextListed: boolean } | null>(null);
  const [listingError, setListingError] = useState<string | null>(null);
  const [localFlash, setLocalFlash] = useState<string | null>(null);
  const routeFlash = (location.state as { flash?: string } | null)?.flash;
  const flash = localFlash ?? routeFlash;

  if (query.isPending) return <LoadingState label="Loading product" lines={6} />;
  if (query.isError) {
    if (isRepositoryError(query.error) && query.error.kind !== 'not_found' && query.error.kind !== 'unauthorised') {
      return <ErrorState error={query.error} onRetry={() => void query.refetch()} />;
    }
    return <ProductNotFound productsPath={productsPath} />;
  }

  const product = query.data;
  const { content, offer } = product;
  const ownedHere = product.ownerStoreId === membership.storeId;
  const canManage = access === 'manage' && ownedHere;
  const canToggleListing = can('offers.price_and_activation') && membership.storeStatus !== 'suspended' && product.moderation.status === 'approved';
  const storeApproved = membership.storeStatus === 'approved';
  const mode = contentEditMode(product.moderation.status);
  const listing = listingLabel({ moderationStatus: product.moderation.status, isListed: offer.isListed });
  const stock = stockLabel(product.stock);
  const pendingChange = product.changeRequest?.status === 'pending';
  const demoThumb = fixtureControls?.getDemoThumbnail?.(product.productId) ?? null;
  const offPct = discountPercent(offer.pricePaise, offer.originalPricePaise);
  const statusDot = MODERATION_DOT[product.moderation.status];
  const statusTone = MODERATION_TEXT_TONE[product.moderation.status];

  const showUnlist = canToggleListing && offer.isListed;
  const showRelist = canToggleListing && !offer.isListed && storeApproved;
  const showEditDraft = canManage && mode === 'edit_draft';
  const showRequestChanges = canManage && mode === 'change_request' && !pendingChange;
  const hasHeaderActions = showUnlist || showRelist || showEditDraft || showRequestChanges;

  const headerActions = hasHeaderActions ? (
    <div className="prd-detail-actions">
      {showUnlist ? (
        <Button
          variant="secondary"
          onClick={() => {
            setListingError(null);
            setConfirmListing({ nextListed: false });
          }}
        >
          Unlist product
        </Button>
      ) : showRelist ? (
        <Button
          variant="secondary"
          onClick={() => {
            setListingError(null);
            setConfirmListing({ nextListed: true });
          }}
        >
          Re-list product
        </Button>
      ) : null}

      {showEditDraft ? (
        <ButtonLink to={`${productsPath}/${product.productId}/edit`}>Edit draft</ButtonLink>
      ) : showRequestChanges ? (
        <ButtonLink to={`${productsPath}/${product.productId}/edit`}>Request changes</ButtonLink>
      ) : null}
    </div>
  ) : undefined;

  return (
    <div className="prd-detail-page">
      <Link to={productsPath} className="back-link">
        <Icon name="chevronRight" size={16} className="back-link__icon" />
        All products
      </Link>
      <PageHeader
        title={content.name}
        lede={[product.categoryName ?? 'No category', content.brand].filter(Boolean).join(', ')}
        actions={headerActions}
      />
      <div className="stack">
        {flash !== undefined ? (
          <p className="flash" role="status">
            <Icon name="check" size={18} />
            {flash}
          </p>
        ) : null}
        <SimulatedModerationNote />
        <CatalogAccessNotice />
        {!ownedHere ? (
          <div className="notice" role="note">
            <Icon name="info" size={18} />
            <p>
              <strong>MYOON catalog product.</strong> {membership.storeName} sells this product, but its details are managed by MYOON and
              cannot be edited here.
            </p>
          </div>
        ) : null}
        <ModerationBanner
          product={product}
          editPath={canManage && mode === 'edit_draft' ? `${productsPath}/${product.productId}/edit` : undefined}
        />
        <ChangeRequestPanel product={product} canManage={canManage} />

        <div className="prd-detail-grid">
          <div className="prd-detail-grid__main">
            <GalleryCard product={product} demoThumb={demoThumb} />

            <Panel title="Details">
              <dl className="facts">
                <div>
                  <dt>Category</dt>
                  <dd>{product.categoryName ?? <span className="muted">Not chosen</span>}</dd>
                </div>
                <div>
                  <dt>Brand</dt>
                  <dd>{content.brand === '' ? <span className="muted">None</span> : content.brand}</dd>
                </div>
                <div>
                  <dt>Description</dt>
                  <dd className="facts__long">{content.description ?? <span className="muted">Not written yet</span>}</dd>
                </div>
              </dl>
            </Panel>

            <Panel
              title="Sizes, colours and stock"
              aside={
                <div className="prd-detail-variants-aside">
                  <span>{stock.text}</span>
                  {product.moderation.status === 'approved' ? (
                    <Link to={`${basePath}/inventory?q=${encodeURIComponent(content.name)}`} className="prd-inline-link">
                      Manage stock
                    </Link>
                  ) : null}
                </div>
              }
            >
              {content.hasVariants ? (
                content.variants.length === 0 ? (
                  <p className="muted">No sizes or colours yet.</p>
                ) : (
                  <DataTable
                    caption="Sizes and colours"
                    columns={VARIANT_COLUMNS}
                    rows={content.variants}
                    rowKey={(v) => v.variantId ?? variantLabel(v)}
                  />
                )
              ) : (
                <dl className="facts">
                  <div>
                    <dt>SKU</dt>
                    <dd>{content.baseSku ?? <span className="muted">Not set</span>}</dd>
                  </div>
                  <div>
                    <dt>Stock</dt>
                    <dd className="num">{content.baseStockQuantity ?? <span className="muted">Not entered</span>}</dd>
                  </div>
                </dl>
              )}
            </Panel>

            <SizeGuidePanel product={product} />
          </div>

          <div className="prd-detail-grid__side">
            {canManage && mode === 'edit_draft' ? <SubmitChecklist product={product} /> : null}

            <Panel title="Price and listing">
              <dl className="facts">
                <div>
                  <dt>Selling price</dt>
                  <dd className="prd-detail-price num">
                    {offer.pricePaise === null ? <span className="muted">Not set</span> : formatPaise(offer.pricePaise)}
                    {offPct !== null ? <span className="prd-price-off">-{offPct}% off MRP</span> : null}
                  </dd>
                </div>
                {offer.originalPricePaise !== null ? (
                  <div>
                    <dt>Price before discount</dt>
                    <dd className="num">
                      <s>{formatPaise(offer.originalPricePaise)}</s>
                    </dd>
                  </div>
                ) : null}
                <div>
                  <dt>Customers</dt>
                  <dd>
                    <Badge tone={listing.tone}>{listing.label}</Badge>
                  </dd>
                </div>
              </dl>
              {product.moderation.status === 'approved' ? (
                <p className="field__hint">
                  Need to adjust live pricing?{' '}
                  <Link to={`${basePath}/inventory?q=${encodeURIComponent(content.name)}`} className="prd-inline-link">
                    Open Inventory &amp; pricing
                  </Link>
                  .
                </p>
              ) : null}
            </Panel>

            <Panel title="Tax classification">
              <dl className="facts">
                <div>
                  <dt>HSN code</dt>
                  <dd className="num">{content.hsn.code ?? <span className="muted">Not entered</span>}</dd>
                </div>
                <div>
                  <dt>Check</dt>
                  <dd>
                    {content.hsn.code !== null && content.hsn.code !== '' && content.hsn.verification === 'verified' ? (
                      <HsnVerifiedStatus />
                    ) : content.hsn.verification === 'rejected' ? (
                      <Badge tone="danger">Rejected by MYOON</Badge>
                    ) : (
                      <Badge tone="warn">Not verified yet</Badge>
                    )}
                  </dd>
                </div>
              </dl>
              <p className="field__hint">MYOON verifies HSN codes during review. A code you enter stays unverified until then.</p>
            </Panel>

            <Panel title="Record">
              <dl className="facts">
                <div>
                  <dt>Status</dt>
                  <dd>
                    <span className={statusTone !== undefined ? `prd-status prd-status--${statusTone}` : 'prd-status'}>
                      <span className={`prd-dot prd-dot--${statusDot}`} aria-hidden="true" />
                      {MODERATION_LABELS[product.moderation.status]}
                    </span>
                  </dd>
                </div>
                <div>
                  <dt>Product ID</dt>
                  <dd className="num">{product.productId}</dd>
                </div>
                {product.moderation.submittedAt !== null ? (
                  <div>
                    <dt>Submitted</dt>
                    <dd>{formatDateTime(product.moderation.submittedAt)}</dd>
                  </div>
                ) : null}
                {product.moderation.reviewedAt !== null ? (
                  <div>
                    <dt>Reviewed</dt>
                    <dd>{formatDateTime(product.moderation.reviewedAt)}</dd>
                  </div>
                ) : null}
                <div>
                  <dt>Last updated</dt>
                  <dd>{formatDateTime(product.updatedAt)}</dd>
                </div>
                <div>
                  <dt>Owned by</dt>
                  <dd>{ownedHere ? membership.storeName : 'MYOON catalog'}</dd>
                </div>
              </dl>
            </Panel>
          </div>
        </div>
      </div>

      {confirmListing !== null ? (
        <ProductActionDialog
          title={confirmListing.nextListed ? 'Re-list product' : 'Unlist product'}
          subtitle={content.name}
          confirmLabel={confirmListing.nextListed ? 'Re-list product' : 'Unlist product'}
          pending={toggleListing.isPending}
          error={listingError}
          onConfirm={() => {
            setListingError(null);
            toggleListing.mutate(
              {
                productId: product.productId,
                offerId: product.offerId,
                isActive: confirmListing.nextListed,
                requestId: newRequestId(),
              },
              {
                onSuccess: () => {
                  const text = confirmListing.nextListed ? 'Product re-listed to customers.' : 'Product unlisted from customers.';
                  setLocalFlash(text);
                  setConfirmListing(null);
                },
                onError: (err) => {
                  setListingError(err instanceof Error ? err.message : 'Could not update listing status.');
                },
              },
            );
          }}
          onClose={() => {
            setConfirmListing(null);
            setListingError(null);
          }}
        >
          <p>
            {confirmListing.nextListed
              ? 'Customers in approved stores will be able to see and purchase this product again.'
              : 'Hides this product from customers without deleting its details, variants, or MYOON approval.'}
          </p>
        </ProductActionDialog>
      ) : null}
    </div>
  );
}
