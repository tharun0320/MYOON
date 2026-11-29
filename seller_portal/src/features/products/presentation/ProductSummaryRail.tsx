import { useFormContext, useWatch } from 'react-hook-form';
import {
  MAX_PRODUCT_IMAGES,
  SIZE_GUIDE_TEMPLATES,
  changedContentFields,
  formatPaise,
  parseRupeesToPaise,
  submissionIssues,
  type CategoryOption,
  type ProductImage,
  type SellerProductDetail,
} from '@myoon/contracts';
import { Icon } from '../../../shared/ui/Icon';
import { getLocalImagePreview } from '../local-image-previews';
import { templateOfCategory, toContent, toOffer, type ProductFormValues } from '../product-form';
import { CHANGE_FIELD_LABELS, discountPercent } from './product-labels';
import { ProductThumb } from './ProductThumb';

interface ProductSummaryRailProps {
  categories: readonly CategoryOption[];
  isChangeRequest: boolean;
  product: SellerProductDetail | undefined;
  coverDemoThumb: string | null;
}

interface ReadinessItem {
  label: string;
  targetId: string;
  done: boolean;
}

function evaluateRailDiagnostics(
  form: ProductFormValues,
  isChangeRequest: boolean,
  product: SellerProductDetail | undefined,
  categories: readonly CategoryOption[],
): { issues: readonly { path: string; message: string }[]; changedFields: readonly (keyof typeof CHANGE_FIELD_LABELS)[] } {
  try {
    const content = toContent(form, product?.content);
    const offer = toOffer(form, product?.offer);
    const issues = submissionIssues(content, offer, { sizeGuideTemplate: templateOfCategory(categories, form.categoryId), requireSizeGuide: !isChangeRequest });
    const changedFields = isChangeRequest && product !== undefined ? changedContentFields(product.content, content) : [];
    return { issues, changedFields };
  } catch {
    return { issues: [], changedFields: [] };
  }
}

/** Sticky Section G summary sidebar: live preview card, variant/pricing overview, and submission readiness checks. */
export function ProductSummaryRail({ categories, isChangeRequest, product, coverDemoThumb }: ProductSummaryRailProps) {
  const { control } = useFormContext<ProductFormValues>();
  const form = useWatch({ control }) as ProductFormValues;

  const categoryName = categories.find((c) => c.id === form.categoryId)?.name ?? null;
  const pricePaise = parseRupeesToPaise(form.price);
  const mrpPaise = form.originalPrice.trim() !== '' ? parseRupeesToPaise(form.originalPrice) : null;
  const offPct = discountPercent(pricePaise, mrpPaise);

  const firstImage = form.images[0];
  const thumbImage: ProductImage | null =
    firstImage !== undefined
      ? { kind: 'placeholder', id: firstImage.id, tone: firstImage.tone, altText: firstImage.altText || null }
      : null;
  const localCoverPreview = firstImage !== undefined ? getLocalImagePreview(firstImage.id) : null;
  const coverPreviewSrc = localCoverPreview ?? (firstImage !== undefined ? coverDemoThumb : null);

  const { issues, changedFields } = evaluateRailDiagnostics(form, isChangeRequest, product, categories);
  const guideTemplate = templateOfCategory(categories, form.categoryId);
  const hasSizes = form.hasVariants && form.variants.some((v) => v.sizeLabel.trim() !== '');

  const issuePaths = new Set(issues.map((i) => i.path));
  const readinessChecks: readonly ReadinessItem[] = [
    { label: 'Product name', targetId: 'section-basics', done: form.name.trim() !== '' && !issuePaths.has('name') },
    { label: 'Category', targetId: 'section-basics', done: form.categoryId.trim() !== '' && !issuePaths.has('categoryId') },
    { label: 'Description', targetId: 'section-basics', done: form.description.trim() !== '' && !issuePaths.has('description') },
    { label: 'Cover photo', targetId: 'section-images', done: form.images.length > 0 && !issuePaths.has('images') },
    { label: 'Selling price', targetId: 'section-pricing', done: pricePaise !== null && !issuePaths.has('pricePaise') },
    {
      label: form.hasVariants ? 'Variants, SKU & stock' : 'SKU & stock quantity',
      targetId: 'section-variants',
      done: ![...issuePaths].some((p) => p.startsWith('variants') || p.startsWith('baseSku') || p.startsWith('baseStock')),
    },
    { label: 'HSN code', targetId: 'section-tax', done: form.hsnCode.trim() !== '' && !issuePaths.has('hsn') },
    ...(guideTemplate !== null && SIZE_GUIDE_TEMPLATES[guideTemplate].layout === 'sizes' && hasSizes
      ? [{ label: 'Size guide', targetId: 'section-size-guide', done: ![...issuePaths].some((p) => p.startsWith('sizeGuide')) }]
      : []),
  ];

  const completedCount = readinessChecks.filter((c) => c.done).length;
  const progressPct = Math.round((completedCount / readinessChecks.length) * 100);
  const totalVariantUnits = form.hasVariants
    ? form.variants.reduce((sum, row) => sum + (/^\d+$/.test(row.stock.trim()) ? Number(row.stock.trim()) : 0), 0)
    : /^\d+$/.test(form.baseStock.trim())
      ? Number(form.baseStock.trim())
      : 0;

  return (
    <aside className="prd-summary-rail" aria-label="Review and submission summary">
      <div className="prd-card prd-summary-card">
        <div className="prd-summary-card__head">
          <h2 className="prd-section-title">G. Review &amp; summary</h2>
          <p className="prd-sub">Live catalog preview before saving or submitting</p>
        </div>

        <div className="prd-preview-box">
          <ProductThumb image={thumbImage} name={form.name || 'New product'} size="md" previewSrc={coverPreviewSrc} />
          <div className="prd-preview-box__body">
            <p className="prd-preview-box__title">{form.name.trim() !== '' ? form.name.trim() : 'Untitled product'}</p>
            <p className="prd-sub">{[categoryName ?? 'No category selected', form.brand.trim() || null].filter(Boolean).join(' · ')}</p>
            <div className="prd-preview-box__price">
              <span className="num">{pricePaise !== null ? formatPaise(pricePaise) : 'Price not set'}</span>
              {pricePaise !== null && mrpPaise !== null && mrpPaise > pricePaise ? (
                <span className="prd-price-compare num">
                  <s>{formatPaise(mrpPaise)}</s>
                  {offPct !== null ? <span className="prd-price-off">-{offPct}%</span> : null}
                </span>
              ) : null}
            </div>
          </div>
        </div>

        <dl className="prd-summary-facts">
          <div>
            <dt>Images</dt>
            <dd className="num">
              {form.images.length} / {MAX_PRODUCT_IMAGES}
            </dd>
          </div>
          <div>
            <dt>Variants</dt>
            <dd>
              {form.hasVariants ? `${String(form.variants.length)} option${form.variants.length === 1 ? '' : 's'}` : 'One option'}
            </dd>
          </div>
          <div>
            <dt>Total units</dt>
            <dd className="num">{totalVariantUnits}</dd>
          </div>
          <div>
            <dt>HSN code</dt>
            <dd className="num">{form.hsnCode.trim() !== '' ? form.hsnCode.trim() : 'Not entered'}</dd>
          </div>
        </dl>

        {isChangeRequest ? (
          <div className="prd-readiness">
            <p className="prd-readiness__title">Proposed change request</p>
            {changedFields.length === 0 ? (
              <p className="prd-sub">No customer-visible changes entered yet.</p>
            ) : (
              <ul className="prd-cr-fields">
                {changedFields.map((field) => (
                  <li key={field} className="prd-cr-field">
                    <Icon name="check" size={14} />
                    <span>{CHANGE_FIELD_LABELS[field]}</span>
                  </li>
                ))}
              </ul>
            )}
          </div>
        ) : (
          <div className="prd-readiness">
            <div className="prd-readiness__head">
              <p className="prd-readiness__title">Submission readiness</p>
              <span className="prd-readiness__count num">
                {completedCount} / {readinessChecks.length}
              </span>
            </div>
            <div className="prd-readiness__bar" aria-hidden="true">
              <span className="prd-readiness__fill" style={{ width: `${String(progressPct)}%` }} />
            </div>
            <ul className="prd-readiness__list">
              {readinessChecks.map((check) => (
                <li key={check.label} className={check.done ? 'prd-check is-done' : 'prd-check'}>
                  <a href={`#${check.targetId}`} className="prd-check__link">
                    <span className="prd-check__dot" aria-hidden="true">
                      {check.done ? <Icon name="check" size={12} /> : null}
                    </span>
                    <span>{check.label}</span>
                  </a>
                </li>
              ))}
            </ul>
          </div>
        )}
      </div>
    </aside>
  );
}
