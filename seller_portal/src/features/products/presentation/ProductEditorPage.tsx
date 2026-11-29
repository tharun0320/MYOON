import { useRef, useState, type ReactNode } from 'react';
import { Controller, FormProvider, useForm, useFormContext, useWatch, type FieldErrors, type FieldPath } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { Link, useNavigate, useParams } from 'react-router';
import {
  changedContentFields,
  contentEditMode,
  describeRepositoryError,
  formatPaise,
  isRepositoryError,
  paise,
  parseRupeesToPaise,
  submissionIssues,
  type RequestId,
  type SellerProductDetail,
  type SubmissionOptions,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { Badge } from '../../../shared/ui/Badge';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { SelectField, TextAreaField, TextField } from '../../../shared/ui/Field';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { ErrorState, LoadingState, PermissionDeniedState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import {
  ProductFormSchema,
  detailToForm,
  emptyForm,
  formFieldForIssue,
  templateOfCategory,
  toContent,
  toOffer,
  type ProductFormValues,
} from '../product-form';
import {
  newRequestId,
  useCategories,
  useCreateChangeRequest,
  useCreateDraft,
  useProduct,
  useSubmitProduct,
  useUpdateDraft,
} from '../product-queries';
import { useCatalogAccess } from './catalog-access';
import { CatalogAccessNotice, HsnVerifiedStatus, SimulatedModerationNote } from './CatalogNotices';
import { ImagesEditor } from './ImagesEditor';
import { ModerationBanner, ProductNotFound } from './ModerationBanner';
import { ProductSpecsHelper } from './ProductSpecsHelper';
import { ProductSummaryRail } from './ProductSummaryRail';
import { SizeGuideEditor } from './SizeGuideEditor';
import { VariantEditor } from './VariantEditor';
import { CHANGE_FIELD_LABELS, MODERATION_LABELS, MODERATION_TONE, discountPercent } from './product-labels';

type Intent = 'save' | 'submit' | 'change';

const FIELD_LABELS: Record<string, string> = {
  name: 'Product name',
  description: 'Description',
  categoryId: 'Category',
  brand: 'Brand',
  images: 'Photos',
  hsnCode: 'HSN code',
  price: 'Price',
  originalPrice: 'Price before discount',
  variants: 'Sizes and colours',
  baseSku: 'SKU',
  baseStock: 'Stock quantity',
  sizeLabel: 'size',
  colorName: 'colour',
  sku: 'SKU',
  stock: 'stock',
  altText: 'description',
  sizeGuide: 'Size guide',
};

interface SummaryItem {
  name: string;
  label: string;
  message: string;
}

function summaryLabel(path: string[]): string {
  const [head, index, leaf] = path;
  if (head === 'variants' && index !== undefined && leaf !== undefined) return `Option ${String(Number(index) + 1)} ${FIELD_LABELS[leaf] ?? leaf}`;
  if (head === 'images' && index !== undefined) return `Photo ${String(Number(index) + 1)} description`;
  if (head === 'sizeGuide') return 'Size guide';
  return FIELD_LABELS[head ?? ''] ?? head ?? '';
}

/** Flattens React Hook Form's nested errors into a readable list for the error summary. */
function flattenErrors(errors: FieldErrors<ProductFormValues>): SummaryItem[] {
  const items: SummaryItem[] = [];
  const visit = (node: unknown, path: string[]) => {
    if (node === null || typeof node !== 'object') return;
    const record = node as Record<string, unknown>;
    if (typeof record.message === 'string' && record.message !== '') {
      items.push({ name: path.join('.'), label: summaryLabel(path), message: record.message });
    }
    for (const [key, value] of Object.entries(record)) {
      if (key === 'ref' || key === 'message' || key === 'type' || key === 'types') continue;
      visit(value, [...path, key]);
    }
  };
  visit(errors, []);
  return items;
}

function ErrorSummary({ items, onFocus }: { items: SummaryItem[]; onFocus: (name: string) => void }) {
  return (
    <div className="error-summary" role="alert" tabIndex={-1} aria-labelledby="error-summary-title">
      <p id="error-summary-title" className="error-summary__title">
        {items.length === 1 ? 'Fix 1 thing before continuing' : `Fix ${String(items.length)} things before continuing`}
      </p>
      <ul>
        {items.map((item) => (
          <li key={item.name}>
            <button
              type="button"
              className="error-summary__link"
              onClick={() => {
                onFocus(item.name);
              }}
            >
              {item.label}: {item.message}
            </button>
          </li>
        ))}
      </ul>
    </div>
  );
}

/** Keeps the same request id when the same payload is retried, so a retry cannot apply twice. */
function useRequestIds() {
  const pending = useRef(new Map<string, RequestId>());
  return {
    idFor(key: string): RequestId {
      const existing = pending.current.get(key);
      if (existing !== undefined) return existing;
      const id = newRequestId();
      pending.current.set(key, id);
      return id;
    },
    clear() {
      pending.current.clear();
    },
  };
}

function ServerError({ error, onReload }: { error: unknown; onReload: () => void }) {
  if (isRepositoryError(error) && error.code === 'REVISION_MISMATCH') {
    return (
      <div className="notice notice--warn" role="alert">
        <Icon name="alert" size={18} />
        <div>
          <p>
            <strong>This product was changed somewhere else.</strong> Your edits were not saved. Load the latest version, then make your
            changes again.
          </p>
          <Button variant="secondary" size="sm" onClick={onReload}>
            Load the latest version
          </Button>
        </div>
      </div>
    );
  }
  const { title, detail } = isRepositoryError(error)
    ? describeRepositoryError(error)
    : { title: 'Something went wrong', detail: 'The request failed for an unexpected reason. Try again.' };
  return (
    <div className="notice notice--warn" role="alert">
      <Icon name="alert" size={18} />
      <p>
        <strong>{title}.</strong> {detail} Your edits are still on this page.
      </p>
    </div>
  );
}

function HsnStatus({ product }: { product: SellerProductDetail | undefined }) {
  const { control } = useFormContext<ProductFormValues>();
  const code = useWatch({ control, name: 'hsnCode' }).trim();
  const verifiedAndUnchanged =
    code !== '' && product?.content.hsn.verification === 'verified' && product.content.hsn.code === code;
  if (code === '') return <Badge tone="muted">No code entered</Badge>;
  if (verifiedAndUnchanged) return <HsnVerifiedStatus />;
  if (product?.content.hsn.verification === 'rejected' && product.content.hsn.code === code) {
    return <Badge tone="danger">Rejected by MYOON</Badge>;
  }
  return <Badge tone="warn">Not verified yet</Badge>;
}

function DiscountPreviewBar() {
  const { control } = useFormContext<ProductFormValues>();
  const priceText = useWatch({ control, name: 'price' });
  const mrpText = useWatch({ control, name: 'originalPrice' });
  const pricePaise = parseRupeesToPaise(priceText);
  const mrpPaise = mrpText.trim() !== '' ? parseRupeesToPaise(mrpText) : null;
  const pct = discountPercent(pricePaise, mrpPaise);

  if (pricePaise === null || mrpPaise === null || mrpPaise <= pricePaise) return null;
  const savings = mrpPaise - pricePaise;
  return (
    <div className="prd-discount-preview" role="status">
      <Icon name="tag" size={16} />
      <span>
        Customer sees <strong>{formatPaise(pricePaise)}</strong> against <s>{formatPaise(mrpPaise)}</s> MRP (
        {pct !== null ? `${String(pct)}% off` : `saves ${formatPaise(paise(savings))}`})
      </span>
    </div>
  );
}

function countLiveSubmissionIssues(values: ProductFormValues, product: SellerProductDetail | undefined, options: SubmissionOptions): number {
  try {
    return submissionIssues(toContent(values, product?.content), toOffer(values, product?.offer), options).length;
  } catch {
    return 1;
  }
}

interface EditorProps {
  product: SellerProductDetail | undefined;
  onReload: () => Promise<unknown>;
}

function ProductEditor({ product, onReload }: EditorProps) {
  const { fixtureControls } = useRepositories();
  const navigate = useNavigate();
  const { basePath } = useActiveStore();
  const productsPath = `${basePath}/products`;
  const mode = product === undefined ? 'create' : contentEditMode(product.moderation.status);
  const isChange = mode === 'change_request';
  const categories = useCategories();
  const initialValues = product === undefined ? emptyForm() : detailToForm(product, isChange);
  const form = useForm<ProductFormValues>({
    resolver: zodResolver(ProductFormSchema),
    defaultValues: initialValues,
    mode: 'onTouched',
  });
  const [summary, setSummary] = useState<SummaryItem[]>([]);
  const [serverError, setServerError] = useState<unknown>(null);
  const summaryRef = useRef<HTMLDivElement>(null);
  const requestIds = useRequestIds();
  const createDraft = useCreateDraft();
  const updateDraft = useUpdateDraft(product);
  const submit = useSubmitProduct();
  const changeRequest = useCreateChangeRequest(product);
  const busy = createDraft.isPending || updateDraft.isPending || submit.isPending || changeRequest.isPending;

  const watched = { ...initialValues, ...useWatch({ control: form.control }) } as ProductFormValues;
  const coverDemoThumb = product !== undefined ? (fixtureControls?.getDemoThumbnail?.(product.productId) ?? null) : null;

  // The category decides whether a size guide is required; change requests on older products may stay without one.
  const submissionOptions = (values: ProductFormValues): SubmissionOptions => ({
    sizeGuideTemplate: templateOfCategory(categories.data ?? [], values.categoryId),
    requireSizeGuide: !isChange,
  });
  const liveIssuesCount = countLiveSubmissionIssues(watched, product, submissionOptions(watched));
  const readyForSubmit = liveIssuesCount === 0;

  const showSummary = (items: SummaryItem[]) => {
    setSummary(items);
    requestAnimationFrame(() => summaryRef.current?.querySelector<HTMLElement>('[role="alert"]')?.focus());
  };

  const onValid = (intent: Intent) => async (values: ProductFormValues) => {
    setServerError(null);
    const content = toContent(values, product?.content);
    const offer = toOffer(values, product?.offer);

    if (intent !== 'save') {
      const issues = submissionIssues(content, offer, submissionOptions(values));
      if (issues.length > 0) {
        const items: SummaryItem[] = issues.map((issue) => {
          const name = formFieldForIssue(issue.path);
          form.setError(name as FieldPath<ProductFormValues>, { type: 'submission', message: issue.message });
          return { name, label: summaryLabel(name.split('.')), message: issue.message };
        });
        showSummary(items);
        return;
      }
    }
    if (intent === 'change' && product !== undefined && changedContentFields(product.content, content).length === 0) {
      setServerError(new Error('no-changes'));
      showSummary([{ name: 'name', label: 'Change request', message: 'Nothing customers see has changed yet.' }]);
      return;
    }
    setSummary([]);

    try {
      if (intent === 'change') {
        await changeRequest.mutateAsync({ content, requestId: requestIds.idFor(`change:${JSON.stringify(content)}`) });
        requestIds.clear();
        await navigate(`${productsPath}/${product?.productId ?? ''}`, {
          state: { flash: 'Change request sent. Customers keep seeing the current version until MYOON approves it.' },
        });
        return;
      }
      const input = { requestId: requestIds.idFor(`save:${JSON.stringify({ content, offer })}`), content, offer };
      const saved = product === undefined ? await createDraft.mutateAsync(input) : await updateDraft.mutateAsync(input);
      requestIds.clear();
      if (intent === 'save') {
        await navigate(`${productsPath}/${saved.productId}`, { state: { flash: 'Draft saved.' } });
        return;
      }
      try {
        await submit.mutateAsync({ product: saved, requestId: newRequestId() });
        await navigate(`${productsPath}/${saved.productId}`, { state: { flash: 'Submitted for review.' } });
      } catch (error) {
        const reason = isRepositoryError(error) ? error.message : 'It could not be submitted.';
        await navigate(`${productsPath}/${saved.productId}`, { state: { flash: `Draft saved, but not submitted. ${reason}` } });
      }
    } catch (error) {
      setServerError(error);
    }
  };

  const onInvalid = (errors: FieldErrors<ProductFormValues>) => {
    showSummary(flattenErrors(errors));
  };

  const categoryOptions = [
    { value: '', label: categories.isPending ? 'Loading categories' : 'Choose a category' },
    ...(categories.data ?? []).map((c) => ({ value: c.id, label: c.name })),
  ];
  const errors = form.formState.errors;

  return (
    <FormProvider {...form}>
      <form className="editor prd-editor" noValidate onSubmit={(event) => void form.handleSubmit(onValid('save'), onInvalid)(event)}>
        <div ref={summaryRef}>
          {summary.length > 0 ? (
            <ErrorSummary
              items={summary}
              onFocus={(name) => {
                try {
                  form.setFocus(name as FieldPath<ProductFormValues>);
                } catch {
                  /* array-level errors have no single input */
                }
              }}
            />
          ) : null}
          {serverError !== null && !(serverError instanceof Error && serverError.message === 'no-changes') ? (
            <ServerError
              error={serverError}
              onReload={() => {
                void onReload().then((fresh) => {
                  const detail = (fresh as { data?: SellerProductDetail }).data;
                  if (detail !== undefined) form.reset(detailToForm(detail, contentEditMode(detail.moderation.status) === 'change_request'));
                  setServerError(null);
                });
              }}
            />
          ) : null}
        </div>

        <div className="prd-editor-layout">
          <div className="prd-editor-main">
            <section id="section-basics" className="prd-card prd-section-card" aria-labelledby="heading-basics">
              <div className="prd-section-head">
                <h2 id="heading-basics" className="prd-section-title">
                  A. Basic information
                </h2>
                <p className="prd-sub">Core title, category, and customer-facing description</p>
              </div>
              <div className="form-grid">
                <TextField
                  label="Product name"
                  error={errors.name?.message}
                  autoComplete="off"
                  hint={`${String(watched.name.length)} / 160 characters`}
                  {...form.register('name')}
                />
                <div className="form-grid form-grid--2">
                  <TextField
                    label="Brand"
                    labelNote="optional"
                    error={errors.brand?.message}
                    hint={`${String(watched.brand.length)} / 80 characters`}
                    {...form.register('brand')}
                  />
                  <Controller
                    control={form.control}
                    name="categoryId"
                    render={({ field }) => (
                      <SelectField
                        label="Category"
                        options={categoryOptions}
                        disabled={categories.isPending}
                        error={errors.categoryId?.message}
                        hint="Single-level catalog category. Subcategory hierarchy is proposed for the next contract version."
                        name={field.name}
                        ref={field.ref}
                        value={field.value}
                        onBlur={field.onBlur}
                        onChange={(event) => {
                          field.onChange(event.target.value);
                        }}
                      />
                    )}
                  />
                </div>
                <TextAreaField
                  label="Description"
                  rows={5}
                  error={errors.description?.message}
                  hint={`Fabric, fit, care and anything a customer should know. ${String(watched.description.length)} / 4,000 characters.`}
                  {...form.register('description')}
                />
              </div>
            </section>

            <section id="section-images" className="prd-card prd-section-card" aria-labelledby="heading-images">
              <div className="prd-section-head">
                <h2 id="heading-images" className="prd-section-title">
                  B. Product images
                </h2>
                <p className="prd-sub">Cover photo, gallery order, and accessibility descriptions</p>
              </div>
              <ImagesEditor disabled={busy} coverDemoThumb={coverDemoThumb} />
            </section>

            <section id="section-variants" className="prd-card prd-section-card" aria-labelledby="heading-variants">
              <div className="prd-section-head">
                <h2 id="heading-variants" className="prd-section-title">
                  C. Product variants
                </h2>
                <p className="prd-sub">Sizes, colours, variant SKUs, and starting stock</p>
              </div>
              <VariantEditor disabled={busy} liveStockNote={isChange} />
            </section>

            <section id="section-size-guide" className="prd-card prd-section-card" aria-labelledby="heading-size-guide">
              <div className="prd-section-head">
                <h2 id="heading-size-guide" className="prd-section-title">
                  D. Size guide
                </h2>
                <p className="prd-sub">Measurements for each size, shown to customers in the app’s Size Guide</p>
              </div>
              <SizeGuideEditor disabled={busy} categories={categories.data ?? []} categoriesReady={categories.isSuccess} />
            </section>

            <section id="section-pricing" className="prd-card prd-section-card" aria-labelledby="heading-pricing">
              <div className="prd-section-head">
                <h2 id="heading-pricing" className="prd-section-title">
                  E. Pricing and tax
                </h2>
                <p className="prd-sub">Selling price, MRP comparison, and GST HSN classification</p>
              </div>
              {isChange ? (
                <div className="notice" role="note" style={{ marginBottom: 14 }}>
                  <Icon name="info" size={18} />
                  <p>Prices are not part of a change request. Manage live pricing from Inventory &amp; pricing.</p>
                </div>
              ) : null}
              <div className="form-grid form-grid--2">
                <TextField
                  label="Selling price (₹)"
                  inputMode="decimal"
                  placeholder="e.g. 1899"
                  readOnly={isChange}
                  error={errors.price?.message}
                  {...form.register('price')}
                />
                <TextField
                  label="Price before discount (₹)"
                  labelNote="optional"
                  inputMode="decimal"
                  readOnly={isChange}
                  error={errors.originalPrice?.message}
                  hint="MRP shown crossed out. Must be higher than the selling price."
                  {...form.register('originalPrice')}
                />
              </div>
              <DiscountPreviewBar />
              <p className="field__hint" style={{ marginTop: 8 }}>
                Prices are stored in whole paise and validated by MYOON on the server.
              </p>

              <hr className="prd-divider" id="section-tax" />

              <div className="prd-tax-row">
                <div className="prd-tax-row__field">
                  <TextField
                    label="HSN code"
                    inputMode="numeric"
                    placeholder="e.g. 6206"
                    error={errors.hsnCode?.message}
                    hint="4 to 8 digits from your GST records. MYOON verifies HSN and determines applicable GST rates during review; tax is not calculated in the browser."
                    {...form.register('hsnCode')}
                  />
                </div>
                <div className="prd-tax-row__badge">
                  <HsnStatus product={product} />
                </div>
              </div>
            </section>

            <section id="section-specs" className="prd-card prd-section-card" aria-labelledby="heading-specs">
              <div className="prd-section-head">
                <h2 id="heading-specs" className="prd-section-title">
                  F. Product information
                </h2>
                <p className="prd-sub">Material, care instructions, pattern/style, and origin helper</p>
              </div>
              <ProductSpecsHelper disabled={busy} />
            </section>

            <div className="action-bar prd-action-footer">
              <ButtonLink to={product === undefined ? productsPath : `${productsPath}/${product.productId}`} variant="ghost">
                Cancel
              </ButtonLink>
              <span className="action-bar__status" role="status" aria-live="polite">
                {busy
                  ? 'Saving…'
                  : isChange
                    ? 'Changes are reviewed by MYOON before customers see them.'
                    : readyForSubmit
                      ? 'All required review fields are filled in.'
                      : `${String(liveIssuesCount)} check${liveIssuesCount === 1 ? '' : 's'} remaining to submit`}
              </span>
              {isChange ? (
                <Button disabled={busy} onClick={() => void form.handleSubmit(onValid('change'), onInvalid)()}>
                  Send change request
                </Button>
              ) : (
                <>
                  <Button type="submit" variant="secondary" disabled={busy}>
                    Save draft
                  </Button>
                  <Button
                    disabled={busy}
                    className={!readyForSubmit ? 'prd-btn-soft-blocked' : undefined}
                    data-ready={readyForSubmit}
                    onClick={() => void form.handleSubmit(onValid('submit'), onInvalid)()}
                  >
                    Submit for review
                  </Button>
                </>
              )}
            </div>
          </div>

          <ProductSummaryRail
            categories={categories.data ?? []}
            isChangeRequest={isChange}
            product={product}
            coverDemoThumb={coverDemoThumb}
          />
        </div>
      </form>
    </FormProvider>
  );
}

function BackLink({ to, label }: { to: string; label: string }) {
  return (
    <Link to={to} className="back-link">
      <Icon name="chevronRight" size={16} className="back-link__icon" />
      {label}
    </Link>
  );
}

export function NewProductPage() {
  const { basePath } = useActiveStore();
  const access = useCatalogAccess();
  const productsPath = `${basePath}/products`;
  return (
    <div className="prd-editor-page">
      <BackLink to={productsPath} label="All products" />
      <PageHeader title="New product" lede="Starts as a draft that only your store can see. Submit it when it is ready for MYOON to review." />
      <div className="stack">
        <SimulatedModerationNote />
        {access === 'manage' ? (
          <ProductEditor product={undefined} onReload={() => Promise.resolve()} />
        ) : access === 'store_suspended' ? (
          <CatalogAccessNotice />
        ) : (
          <Panel>
            <PermissionDeniedState what="product editing" storePath={productsPath} />
          </Panel>
        )}
      </div>
    </div>
  );
}

export function EditProductPage() {
  const { basePath, membership } = useActiveStore();
  const access = useCatalogAccess();
  const { productId = '' } = useParams();
  const query = useProduct(productId);
  const productsPath = `${basePath}/products`;

  if (query.isPending) return <LoadingState label="Loading product" lines={5} />;
  if (query.isError) {
    if (isRepositoryError(query.error) && query.error.kind !== 'not_found' && query.error.kind !== 'unauthorised') {
      return <ErrorState error={query.error} onRetry={() => void query.refetch()} />;
    }
    return <ProductNotFound productsPath={productsPath} />;
  }

  const product = query.data;
  const mode = contentEditMode(product.moderation.status);
  const title = mode === 'change_request' ? `Request changes: ${product.content.name}` : `Edit: ${product.content.name}`;
  let blocked: ReactNode = null;
  if (access === 'read_only_role') {
    blocked = (
      <Panel>
        <PermissionDeniedState what="product editing" storePath={`${productsPath}/${product.productId}`} />
      </Panel>
    );
  } else if (access === 'store_suspended') {
    blocked = <CatalogAccessNotice />;
  } else if (product.ownerStoreId !== membership.storeId) {
    blocked = (
      <div className="notice" role="note">
        <Icon name="lock" size={18} />
        <p>This product is managed by the MYOON catalog. {membership.storeName} sells it but cannot change its details.</p>
      </div>
    );
  } else if (mode === 'locked') {
    blocked = <ModerationBanner product={product} />;
  } else if (product.changeRequest?.status === 'pending') {
    blocked = (
      <div className="notice notice--warn" role="note">
        <Icon name="clock" size={18} />
        <p>
          A change request for {product.changeRequest.changedFields.map((f) => CHANGE_FIELD_LABELS[f].toLowerCase()).join(', ')} is
          waiting for review. You can send another one after MYOON decides, or withdraw it from the product page.
        </p>
      </div>
    );
  }

  return (
    <div className="prd-editor-page">
      <BackLink to={`${productsPath}/${product.productId}`} label="Back to product" />
      <PageHeader
        title={title}
        lede={
          mode === 'change_request'
            ? 'Customers keep seeing the current version until MYOON approves your changes.'
            : 'Save as often as you like. Submit when everything is filled in.'
        }
        actions={<Badge tone={MODERATION_TONE[product.moderation.status]}>{MODERATION_LABELS[product.moderation.status]}</Badge>}
      />
      <div className="stack">
        <SimulatedModerationNote />
        {blocked ?? (
          <>
            {product.moderation.status === 'rejected' ? (
              <ModerationBanner product={product} editPath={`${productsPath}/${product.productId}/edit`} />
            ) : null}
            <ProductEditor key={`${product.productId}:${String(product.revision)}`} product={product} onReload={() => query.refetch()} />
          </>
        )}
      </div>
    </div>
  );
}
