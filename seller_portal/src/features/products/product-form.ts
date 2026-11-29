/**
 * Editor form model. Inputs stay as text while the person types; the Zod
 * schema validates the text and `formToInput` converts it to contract types
 * (integer paise, integer stock, nullable fields). The server re-validates
 * everything; nothing here is authoritative.
 */
import { z } from 'zod';
import {
  HSN_CODE_PATTERN,
  MAX_INPUT_PAISE,
  MAX_PRODUCT_IMAGES,
  MAX_STOCK_INPUT,
  MAX_VARIANTS,
  SIZE_GUIDE_TEMPLATES,
  SKU_PATTERN,
  SizeGuideBasisSchema,
  SizeGuideTemplateIdSchema,
  SizeGuideUnitSchema,
  VariantIdSchema,
  duplicateVariantIssues,
  formatMeasurement,
  measurementIssue,
  productSizeLabels,
  paiseToRupeesInput,
  parseRupeesToPaise,
  type CategoryOption,
  type OfferTerms,
  type ProductContent,
  type SellerProductDetail,
  type SizeGuide,
  type SizeGuideRow,
  type SizeGuideTemplateId,
} from '@myoon/contracts';

const optionalText = (max: number, label: string) => z.string().trim().max(max, `${label} can be at most ${String(max)} characters`);

const priceText = z
  .string()
  .trim()
  .refine((value) => value === '' || parseRupeesToPaise(value) !== null, 'Enter an amount like 1899 or 1899.50')
  .refine((value) => {
    const paise = parseRupeesToPaise(value);
    return value === '' || (paise !== null && paise > 0 && paise <= MAX_INPUT_PAISE);
  }, 'Enter an amount between ₹0.01 and ₹10,00,000');

const stockText = z
  .string()
  .trim()
  .refine((value) => value === '' || (/^\d+$/.test(value) && Number(value) <= MAX_STOCK_INPUT), `Enter a whole number from 0 to ${String(MAX_STOCK_INPUT)}`);

const skuText = z
  .string()
  .trim()
  .refine((value) => value === '' || SKU_PATTERN.test(value), 'Use letters, numbers, dots, dashes or underscores (up to 40)');

const variantRow = z
  .object({
    variantId: z.string().nullable(),
    sizeLabel: optionalText(20, 'Size'),
    colorName: optionalText(40, 'Colour'),
    sku: skuText,
    stock: stockText,
    /** Existing rows on an approved product keep their live stock; it changes on the Inventory page. */
    stockLocked: z.boolean(),
  })
  .refine((row) => row.sizeLabel !== '' || row.colorName !== '', { message: 'Enter a size or a colour', path: ['sizeLabel'] });

/** A measurement as typed: empty, or a number with at most one decimal place. Range is checked against the unit below. */
const MEASUREMENT_TEXT = /^\d{1,4}(\.\d)?$/;
const measurementText = z
  .string()
  .trim()
  .refine((value) => value === '' || MEASUREMENT_TEXT.test(value), 'Enter a number like 38 or 38.5');

const guideRow = z.object({
  sizeLabel: z.string().nullable(),
  values: z.record(z.string(), measurementText),
});

const sizeGuideForm = z.object({
  /** Template of the chosen category; '' when the category has none (or none is chosen). Set by the editor, not typed. */
  templateId: z.union([z.literal(''), SizeGuideTemplateIdSchema]),
  unit: SizeGuideUnitSchema,
  basis: SizeGuideBasisSchema,
  rows: z.array(guideRow),
  hiddenRows: z.array(guideRow),
  source: optionalText(120, 'Measured by'),
  note: optionalText(400, 'Fit note'),
});

const imageRow = z.object({
  id: z.string().min(1),
  tone: z.number().int().min(0).max(5),
  altText: optionalText(200, 'Photo description'),
});

export const ProductFormSchema = z
  .object({
    name: z.string().trim().min(1, 'Enter a product name').max(160, 'Name can be at most 160 characters'),
    description: optionalText(4000, 'Description'),
    categoryId: z.string(),
    brand: optionalText(80, 'Brand'),
    images: z.array(imageRow).max(MAX_PRODUCT_IMAGES, `Up to ${String(MAX_PRODUCT_IMAGES)} photos`),
    hsnCode: z
      .string()
      .trim()
      .refine((value) => value === '' || HSN_CODE_PATTERN.test(value), 'HSN code must be 4 to 8 digits'),
    price: priceText,
    originalPrice: priceText,
    hasVariants: z.boolean(),
    variants: z.array(variantRow).max(MAX_VARIANTS, `Up to ${String(MAX_VARIANTS)} sizes and colours`),
    baseSku: skuText,
    baseStock: stockText,
    sizeGuide: sizeGuideForm,
  })
  .superRefine((form, ctx) => {
    form.sizeGuide.rows.forEach((row, index) => {
      for (const [key, text] of Object.entries(row.values)) {
        const problem = text.trim() === '' || !MEASUREMENT_TEXT.test(text.trim()) ? null : measurementIssue(Number(text), form.sizeGuide.unit);
        if (problem !== null) ctx.addIssue({ code: 'custom', path: ['sizeGuide', 'rows', index, 'values', key], message: problem });
      }
    });
    const price = parseRupeesToPaise(form.price);
    const original = parseRupeesToPaise(form.originalPrice);
    if (form.originalPrice !== '' && original !== null && (price === null || original <= price)) {
      ctx.addIssue({ code: 'custom', path: ['originalPrice'], message: 'The price before discount must be higher than the selling price' });
    }
    if (form.hasVariants) {
      for (const issue of duplicateVariantIssues(toContent(form))) {
        ctx.addIssue({ code: 'custom', path: issue.path.split('.').map((p) => (/^\d+$/.test(p) ? Number(p) : p)), message: issue.message });
      }
    }
  });

export type ProductFormValues = z.infer<typeof ProductFormSchema>;

const blankToNull = (value: string) => (value.trim() === '' ? null : value.trim());
const stockOrNull = (value: string) => (value.trim() === '' ? null : Number(value));

export function toContent(form: ProductFormValues, previous?: ProductContent): ProductContent {
  const hsnCode = blankToNull(form.hsnCode);
  return {
    name: form.name.trim(),
    description: blankToNull(form.description),
    categoryId: blankToNull(form.categoryId),
    brand: form.brand.trim(),
    images: form.images.map((image) => ({
      kind: 'placeholder' as const,
      id: image.id,
      tone: image.tone,
      altText: blankToNull(image.altText),
    })),
    // Verification is never set by the browser. The server keeps or resets it.
    hsn: { code: hsnCode, verification: previous !== undefined && previous.hsn.code === hsnCode ? previous.hsn.verification : 'unverified' },
    hasVariants: form.hasVariants,
    variants: form.hasVariants
      ? form.variants.map((row) => ({
          variantId: row.variantId === null ? null : VariantIdSchema.parse(row.variantId),
          sizeLabel: blankToNull(row.sizeLabel),
          colorName: blankToNull(row.colorName),
          colorHex: previous?.variants.find((v) => v.variantId === row.variantId)?.colorHex ?? null,
          sku: blankToNull(row.sku),
          stockQuantity: stockOrNull(row.stock),
        }))
      : [],
    baseSku: form.hasVariants ? null : blankToNull(form.baseSku),
    baseStockQuantity: form.hasVariants ? null : stockOrNull(form.baseStock),
    sizeGuide: toSizeGuide(form),
  };
}

const measured = (text: string | undefined) => (text === undefined || text.trim() === '' ? null : Number(text));

/**
 * The form's size guide as the contract stores it. Null when the seller has
 * entered nothing (no measurements, source or note), so an untouched section
 * never creates an empty chart or a change-request field.
 */
export function toSizeGuide(form: ProductFormValues): SizeGuide | null {
  const guide = form.sizeGuide;
  if (guide.templateId === '') return null;
  const template = SIZE_GUIDE_TEMPLATES[guide.templateId];
  const toRow = (row: ProductFormValues['sizeGuide']['rows'][number]): SizeGuideRow => ({
    sizeLabel: row.sizeLabel,
    values: Object.fromEntries(template.fields.map((field) => [field.key, measured(row.values[field.key])])),
  });
  const hasValues = (row: SizeGuideRow) => Object.values(row.values).some((value) => value !== null);
  const rows = guide.rows.map(toRow);
  const hiddenRows = guide.hiddenRows.map(toRow).filter(hasValues);
  if (!rows.some(hasValues) && hiddenRows.length === 0 && guide.source.trim() === '' && guide.note.trim() === '') return null;
  const sizes = productSizeLabels({ hasVariants: form.hasVariants, variants: form.variants.map((v) => ({ sizeLabel: v.sizeLabel })) });
  const notApplicable = template.layout === 'sizes' && sizes.length === 0;
  return {
    status: notApplicable ? 'not_applicable' : 'chart',
    templateId: guide.templateId,
    unit: guide.unit,
    basis: guide.basis,
    rows: notApplicable ? [] : rows,
    hiddenRows,
    source: guide.source.trim(),
    note: blankToNull(guide.note),
  };
}

/** Template of a category, from the category list the server returned. */
export function templateOfCategory(categories: readonly CategoryOption[], categoryId: string): SizeGuideTemplateId | null {
  return categories.find((category) => category.id === categoryId)?.sizeGuideTemplateId ?? null;
}

function emptySizeGuideForm(): ProductFormValues['sizeGuide'] {
  return { templateId: '', unit: 'in', basis: 'garment', rows: [], hiddenRows: [], source: '', note: '' };
}

function sizeGuideToForm(guide: SizeGuide | null): ProductFormValues['sizeGuide'] {
  if (guide === null) return emptySizeGuideForm();
  const toRow = (row: SizeGuideRow) => ({
    sizeLabel: row.sizeLabel,
    values: Object.fromEntries(Object.entries(row.values).map(([key, value]) => [key, value === null ? '' : formatMeasurement(value)])),
  });
  return {
    templateId: guide.templateId,
    unit: guide.unit,
    basis: guide.basis,
    rows: guide.rows.map(toRow),
    hiddenRows: guide.hiddenRows.map(toRow),
    source: guide.source,
    note: guide.note ?? '',
  };
}

export function toOffer(form: ProductFormValues, previous?: OfferTerms): OfferTerms {
  return {
    pricePaise: parseRupeesToPaise(form.price),
    originalPricePaise: form.originalPrice.trim() === '' ? null : parseRupeesToPaise(form.originalPrice),
    // Listing is never changed from the editor; the server keeps drafts unlisted.
    isListed: previous?.isListed ?? false,
  };
}

export function emptyForm(): ProductFormValues {
  return {
    name: '',
    description: '',
    categoryId: '',
    brand: '',
    images: [],
    hsnCode: '',
    price: '',
    originalPrice: '',
    hasVariants: true,
    variants: [],
    baseSku: '',
    baseStock: '',
    sizeGuide: emptySizeGuideForm(),
  };
}

/** Prefill from a saved product. `lockLiveStock` keeps existing rows' stock read-only (approved products). */
export function detailToForm(detail: SellerProductDetail, lockLiveStock: boolean): ProductFormValues {
  const { content, offer } = detail;
  return {
    name: content.name,
    description: content.description ?? '',
    categoryId: content.categoryId ?? '',
    brand: content.brand,
    images: content.images.map((image, index) => ({
      id: image.id,
      tone: image.kind === 'placeholder' ? image.tone : index % 6,
      altText: image.altText ?? '',
    })),
    hsnCode: content.hsn.code ?? '',
    price: offer.pricePaise === null ? '' : paiseToRupeesInput(offer.pricePaise),
    originalPrice: offer.originalPricePaise === null ? '' : paiseToRupeesInput(offer.originalPricePaise),
    hasVariants: content.hasVariants,
    variants: content.variants.map((v) => ({
      variantId: v.variantId,
      sizeLabel: v.sizeLabel ?? '',
      colorName: v.colorName ?? '',
      sku: v.sku ?? '',
      stock: v.stockQuantity === null ? '' : String(v.stockQuantity),
      stockLocked: lockLiveStock,
    })),
    baseSku: content.baseSku ?? '',
    baseStock: content.baseStockQuantity === null ? '' : String(content.baseStockQuantity),
    sizeGuide: sizeGuideToForm(content.sizeGuide),
  };
}

/** Map a contract submission-issue path onto a form field name. */
export function formFieldForIssue(path: string): string {
  if (path === 'variants') return 'variants';
  const match = /^variants\.(\d+)\.stockQuantity$/.exec(path);
  if (match !== null) return `variants.${match[1] ?? '0'}.stock`;
  if (path === 'baseStockQuantity') return 'baseStock';
  return path;
}
