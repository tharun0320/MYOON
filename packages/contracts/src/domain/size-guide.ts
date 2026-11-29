/**
 * Product size guides (approved by the owner 2026-11-26; see
 * docs/MYOON_V2_FINAL_CANCELLATION_AND_SIZE_GUIDE.md, sections B3–B7).
 *
 * Status: PROPOSED for the backend. A seller enters the measurements of one
 * product, per size the product actually offers, in one unit and on one basis
 * (garment or body). The Customer App already shows a size guide from
 * `product_size_guides` (proposal 006) as `{ title, columns, rows, note, source }`;
 * `toCustomerSizeGuide` builds exactly that shape, so the app needs no change.
 *
 * Nothing here invents numbers: rows start empty and only the seller fills them.
 */
import { z } from 'zod';

export const SIZE_GUIDE_UNITS = ['in', 'cm'] as const;
export const SizeGuideUnitSchema = z.enum(SIZE_GUIDE_UNITS);
export type SizeGuideUnit = z.infer<typeof SizeGuideUnitSchema>;

export const SIZE_GUIDE_BASES = ['garment', 'body'] as const;
export const SizeGuideBasisSchema = z.enum(SIZE_GUIDE_BASES);
export type SizeGuideBasis = z.infer<typeof SizeGuideBasisSchema>;

export const SIZE_GUIDE_TEMPLATE_IDS = ['kurta', 'shirt', 'dress', 'jacket', 'bottom', 'coord', 'lehenga', 'saree', 'flat'] as const;
export const SizeGuideTemplateIdSchema = z.enum(SIZE_GUIDE_TEMPLATE_IDS);
export type SizeGuideTemplateId = z.infer<typeof SizeGuideTemplateIdSchema>;

/** How a garment measurement is taken. Body measurements are always around the body or along it. */
export type SizeGuideFieldKind = 'circumference' | 'across' | 'length';

export interface SizeGuideField {
  /** Stable key stored with the values. Never reused for a different measurement. */
  key: string;
  label: string;
  required: boolean;
  kind: SizeGuideFieldKind;
  /** One line shown to the seller. */
  howTo: string;
}

export interface SizeGuideTemplate {
  id: SizeGuideTemplateId;
  label: string;
  /** `sizes`: one row per size the product offers. `dimensions`: one row describing the piece. */
  layout: 'sizes' | 'dimensions';
  fields: readonly SizeGuideField[];
}

const f = (key: string, label: string, required: boolean, kind: SizeGuideFieldKind, howTo: string): SizeGuideField => ({ key, label, required, kind, howTo });

const CHEST = f('chest', 'Chest', true, 'circumference', 'All the way around, just under the arms.');
const BUST = f('bust', 'Bust', true, 'circumference', 'All the way around the fullest part of the bust.');
const WAIST = (required: boolean) => f('waist', 'Waist', required, 'circumference', 'All the way around the waistline.');
const HIP = f('hip', 'Hip', false, 'circumference', 'All the way around the fullest part of the hips.');
const SHOULDER = (required: boolean) => f('shoulder', 'Shoulder', required, 'across', 'Straight across the back, shoulder seam to shoulder seam.');
const LENGTH = f('length', 'Length', true, 'length', 'From the highest point of the shoulder (or the waistband) to the hem.');
const SLEEVE = f('sleeve_length', 'Sleeve length', false, 'length', 'From the shoulder seam to the end of the sleeve.');

export const SIZE_GUIDE_TEMPLATES: Readonly<Record<SizeGuideTemplateId, SizeGuideTemplate>> = {
  kurta: { id: 'kurta', label: 'Kurta and tunic', layout: 'sizes', fields: [CHEST, LENGTH, WAIST(false), SHOULDER(false), SLEEVE] },
  shirt: { id: 'shirt', label: 'Shirt and T-shirt', layout: 'sizes', fields: [CHEST, SHOULDER(true), LENGTH, SLEEVE] },
  dress: { id: 'dress', label: 'Dress', layout: 'sizes', fields: [BUST, WAIST(true), LENGTH, HIP] },
  jacket: { id: 'jacket', label: 'Jacket', layout: 'sizes', fields: [CHEST, SHOULDER(true), LENGTH, SLEEVE] },
  bottom: {
    id: 'bottom',
    label: 'Bottoms',
    layout: 'sizes',
    fields: [WAIST(true), f('length', 'Length', true, 'length', 'From the top of the waistband to the hem.'), HIP, f('inseam', 'Inseam', false, 'length', 'From the crotch seam to the hem.')],
  },
  coord: {
    id: 'coord',
    label: 'Co-ord set',
    layout: 'sizes',
    fields: [
      f('top_chest', 'Top chest', true, 'circumference', 'Top: all the way around, just under the arms.'),
      f('top_length', 'Top length', true, 'length', 'Top: from the highest point of the shoulder to the hem.'),
      f('bottom_waist', 'Bottom waist', true, 'circumference', 'Bottom: all the way around the waistband.'),
      f('bottom_length', 'Bottom length', true, 'length', 'Bottom: from the top of the waistband to the hem.'),
    ],
  },
  lehenga: {
    id: 'lehenga',
    label: 'Lehenga',
    layout: 'sizes',
    fields: [WAIST(true), f('skirt_length', 'Skirt length', true, 'length', 'From the top of the waistband to the hem.'), HIP, f('blouse_bust', 'Blouse bust', false, 'circumference', 'Blouse: all the way around the fullest part of the bust.')],
  },
  saree: {
    id: 'saree',
    label: 'Saree',
    layout: 'dimensions',
    fields: [
      f('saree_length', 'Saree length', true, 'length', 'The full length of the saree, end to end.'),
      f('saree_width', 'Saree width', true, 'across', 'Across the saree, border to border.'),
      f('blouse_piece_length', 'Blouse piece length', false, 'length', 'The length of the unstitched blouse piece, if included.'),
    ],
  },
  flat: {
    id: 'flat',
    label: 'Dupatta, stole or scarf',
    layout: 'dimensions',
    fields: [f('length', 'Length', true, 'length', 'End to end, without the tassels.'), f('width', 'Width', true, 'across', 'Across, edge to edge.')],
  },
};

/** The Customer App table holds at most 30 rows (proposal 006). */
export const MAX_SIZE_GUIDE_ROWS = 30;

const BOUNDS: Readonly<Record<SizeGuideUnit, { min: number; max: number }>> = {
  in: { min: 0.5, max: 400 },
  cm: { min: 1, max: 1000 },
};

/** A seller-entered measurement: positive, at most one decimal place. Range checks depend on the unit (see `measurementIssue`). */
export const MeasurementSchema = z
  .number()
  .positive()
  .max(1000)
  .refine((v) => Math.abs(Math.round(v * 10) - v * 10) < 1e-9, 'Use at most one decimal place');

export const SizeGuideRowSchema = z.object({
  /** One of the product's own size labels; null only for a `dimensions` row. */
  sizeLabel: z.string().trim().min(1).max(20).nullable(),
  /** Keyed by template field key. Null means not measured yet. */
  values: z.record(z.string().regex(/^[a-z_]{1,30}$/), MeasurementSchema.nullable()),
});
export type SizeGuideRow = z.infer<typeof SizeGuideRowSchema>;

export const SizeGuideSchema = z.object({
  /** `not_applicable`: the product has nothing to measure for its category (e.g. no sizes). */
  status: z.enum(['not_applicable', 'chart']),
  templateId: SizeGuideTemplateIdSchema,
  unit: SizeGuideUnitSchema,
  basis: SizeGuideBasisSchema,
  rows: z.array(SizeGuideRowSchema).max(50),
  /** Measurements of sizes the product no longer offers. Kept so nothing is silently lost; never shown to customers. */
  hiddenRows: z.array(SizeGuideRowSchema).max(50),
  /** Who measured: required to publish, because the Customer App shows it ("Source: …"). */
  source: z.string().trim().max(120),
  note: z.string().trim().min(1).max(400).nullable(),
});
export type SizeGuide = z.infer<typeof SizeGuideSchema>;

export interface SizeGuideIssue {
  path: string;
  message: string;
}

/* ------------------------------------------------------------------ */
/* Sizes and row synchronisation                                       */
/* ------------------------------------------------------------------ */

const norm = (label: string) => label.trim().toLowerCase();

/** Distinct size labels of a product, in first-seen order. Colours share one chart. */
export function productSizeLabels(content: { hasVariants: boolean; variants: readonly { sizeLabel: string | null }[] }): string[] {
  if (!content.hasVariants) return [];
  const seen = new Set<string>();
  const labels: string[] = [];
  for (const variant of content.variants) {
    const label = variant.sizeLabel?.trim() ?? '';
    if (label === '' || seen.has(norm(label))) continue;
    seen.add(norm(label));
    labels.push(label);
  }
  return labels;
}

interface SyncRow<V> {
  sizeLabel: string | null;
  values: Record<string, V>;
}

/**
 * Lines the chart up with the product's current sizes:
 * - unchanged sizes keep their measurements (matched ignoring case; the current spelling wins);
 * - a new size gets an empty row;
 * - a removed size with any measurement moves to `hiddenRows` (restored if the size comes back);
 *   an empty removed row is dropped.
 * For a `dimensions` template the chart is exactly one row with no size label.
 */
export function syncSizeGuideRows<V>(
  layout: SizeGuideTemplate['layout'],
  rows: readonly SyncRow<V>[],
  hiddenRows: readonly SyncRow<V>[],
  sizeLabels: readonly string[],
  isEmpty: (value: V) => boolean,
): { rows: SyncRow<V>[]; hiddenRows: SyncRow<V>[] } {
  const hasValues = (row: SyncRow<V>) => Object.values(row.values).some((v) => !isEmpty(v));
  if (layout === 'dimensions') {
    const first = rows.find((r) => r.sizeLabel === null) ?? rows[0];
    return { rows: [{ sizeLabel: null, values: { ...(first?.values ?? {}) } }], hiddenRows: [...hiddenRows] };
  }
  const pool = new Map<string, SyncRow<V>>();
  for (const row of [...hiddenRows, ...rows]) if (row.sizeLabel !== null) pool.set(norm(row.sizeLabel), row);
  const wanted = new Set(sizeLabels.map(norm));
  const nextRows = sizeLabels.map((label) => ({ sizeLabel: label, values: { ...(pool.get(norm(label))?.values ?? {}) } }));
  const nextHidden = [...pool.entries()].filter(([key, row]) => !wanted.has(key) && hasValues(row)).map(([, row]) => ({ sizeLabel: row.sizeLabel, values: { ...row.values } }));
  return { rows: nextRows, hiddenRows: nextHidden };
}

/* ------------------------------------------------------------------ */
/* Units                                                               */
/* ------------------------------------------------------------------ */

const CM_PER_INCH = 2.54;

/** Converts one value, rounded to one decimal place. Convert from the original entry each time, never from a converted value. */
export function convertMeasurement(value: number, from: SizeGuideUnit, to: SizeGuideUnit): number {
  if (from === to) return value;
  const raw = from === 'in' ? value * CM_PER_INCH : value / CM_PER_INCH;
  return Math.round(raw * 10) / 10;
}

/** "40", "40.5": no trailing ".0". */
export function formatMeasurement(value: number): string {
  return Number.isInteger(value) ? String(value) : value.toFixed(1);
}

/** Null when the value is acceptable for the unit, otherwise the reason. */
export function measurementIssue(value: number, unit: SizeGuideUnit): string | null {
  if (!Number.isFinite(value)) return 'Enter a number';
  const { min, max } = BOUNDS[unit];
  if (value < min || value > max) return `Enter a value from ${formatMeasurement(min)} to ${formatMeasurement(max)} ${unit}`;
  if (!MeasurementSchema.safeParse(value).success) return 'Use at most one decimal place';
  return null;
}

/* ------------------------------------------------------------------ */
/* Validation                                                          */
/* ------------------------------------------------------------------ */

const rowName = (row: { sizeLabel: string | null }) => (row.sizeLabel === null ? 'the piece' : row.sizeLabel);

/**
 * Checks every save must pass (draft or not): the chart matches the product's
 * sizes, has no duplicate or unknown rows, uses only its template's fields and
 * holds plausible values for its unit.
 */
export function sizeGuideStructureIssues(guide: SizeGuide | null, sizeLabels: readonly string[]): SizeGuideIssue[] {
  if (guide === null) return [];
  const template = SIZE_GUIDE_TEMPLATES[guide.templateId];
  const issues: SizeGuideIssue[] = [];
  const fieldKeys = new Set(template.fields.map((field) => field.key));
  const current = new Set(sizeLabels.map(norm));
  const seen = new Set<string>();
  if (guide.rows.length > MAX_SIZE_GUIDE_ROWS) issues.push({ path: 'sizeGuide', message: `A size guide can list at most ${String(MAX_SIZE_GUIDE_ROWS)} sizes` });

  guide.rows.forEach((row, index) => {
    const at = `sizeGuide.rows.${String(index)}`;
    if (template.layout === 'dimensions') {
      if (row.sizeLabel !== null || index > 0) issues.push({ path: at, message: 'Dimensions describe the piece once, without sizes' });
    } else if (row.sizeLabel === null || !current.has(norm(row.sizeLabel))) {
      issues.push({ path: at, message: `"${row.sizeLabel ?? ''}" is not one of this product's sizes` });
    } else if (seen.has(norm(row.sizeLabel))) {
      issues.push({ path: at, message: `${row.sizeLabel} is listed twice in the size guide` });
    } else {
      seen.add(norm(row.sizeLabel));
    }
    for (const [key, value] of Object.entries(row.values)) {
      if (!fieldKeys.has(key)) {
        issues.push({ path: `${at}.values.${key}`, message: `"${key}" is not a measurement of the ${template.label.toLowerCase()} guide` });
      } else if (value !== null) {
        const problem = measurementIssue(value, guide.unit);
        if (problem !== null) issues.push({ path: `${at}.values.${key}`, message: `${rowName(row)}: ${problem}` });
      }
    }
  });
  if (guide.hiddenRows.some((row) => row.sizeLabel !== null && current.has(norm(row.sizeLabel)))) {
    issues.push({ path: 'sizeGuide', message: 'A size the product offers cannot be hidden from its size guide' });
  }
  return issues;
}

/**
 * Checks before customers can see a chart: every current size (or the piece)
 * has every required measurement, and the source is named.
 */
export function sizeGuideCompletenessIssues(guide: SizeGuide, sizeLabels: readonly string[]): SizeGuideIssue[] {
  if (guide.status === 'not_applicable') return [];
  const template = SIZE_GUIDE_TEMPLATES[guide.templateId];
  const issues: SizeGuideIssue[] = [];
  if (template.layout === 'sizes') {
    const listed = new Set(guide.rows.map((row) => norm(row.sizeLabel ?? '')));
    for (const label of sizeLabels) {
      if (!listed.has(norm(label))) issues.push({ path: 'sizeGuide', message: `Add measurements for size ${label}` });
    }
  } else if (guide.rows.length === 0) {
    issues.push({ path: 'sizeGuide', message: 'Add the dimensions of the piece' });
  }
  guide.rows.forEach((row, index) => {
    for (const field of template.fields) {
      if (field.required && (row.values[field.key] ?? null) === null) {
        issues.push({ path: `sizeGuide.rows.${String(index)}.values.${field.key}`, message: `Enter ${field.label.toLowerCase()} for ${rowName(row)}` });
      }
    }
  });
  if (guide.source.trim() === '') issues.push({ path: 'sizeGuide.source', message: 'Say who measured this product' });
  return issues;
}

/**
 * Publication rule for one product. `template` is the template of the product's
 * category (null: the category has no size guide).
 * - A category with a size chart and a product with sizes needs a complete chart.
 * - Dimensions (sarees, dupattas, stoles) are optional; if given, they must be complete.
 * - `requireForSizes: false` is for change requests on products approved before
 *   size guides existed: they may stay without a chart (no automatic unpublishing),
 *   but a chart they add must be complete.
 */
export function sizeGuidePublishIssues(
  guide: SizeGuide | null,
  template: SizeGuideTemplateId | null,
  sizeLabels: readonly string[],
  options: { requireForSizes: boolean },
): SizeGuideIssue[] {
  const needsChart = options.requireForSizes && template !== null && SIZE_GUIDE_TEMPLATES[template].layout === 'sizes' && sizeLabels.length > 0;
  if (guide === null || guide.status === 'not_applicable') {
    return needsChart ? [{ path: 'sizeGuide', message: 'Add a size guide for this product’s sizes' }] : [];
  }
  if (template !== null && guide.templateId !== template) {
    return [{ path: 'sizeGuide', message: 'The size guide does not match the product’s category' }];
  }
  return sizeGuideCompletenessIssues(guide, sizeLabels);
}

/* ------------------------------------------------------------------ */
/* Customer App shape (product_size_guides, proposal 006)              */
/* ------------------------------------------------------------------ */

/** What `get_product_details` returns as `sizeGuide`, and what the Customer App draws. */
export interface CustomerSizeGuide {
  title: string;
  columns: string[];
  rows: string[][];
  note: string | null;
  source: string;
}

const BASIS_NOTE: Readonly<Record<SizeGuideBasis, (unit: SizeGuideUnit) => string>> = {
  garment: (unit) => `Garment measurements in ${unit === 'in' ? 'inches' : 'centimetres'}, taken on the product itself. Around-the-body values are full circumferences.`,
  body: (unit) => `Body measurements in ${unit === 'in' ? 'inches' : 'centimetres'}: the body each size is made to fit.`,
};

/**
 * Builds the customer-facing chart, or null when there is nothing trustworthy to
 * show (not applicable, incomplete, or no source). Empty optional cells show "—".
 * Hidden rows are never included.
 */
export function toCustomerSizeGuide(guide: SizeGuide | null, sizeLabels: readonly string[]): CustomerSizeGuide | null {
  if (guide === null || guide.status === 'not_applicable') return null;
  if (sizeGuideStructureIssues(guide, sizeLabels).length > 0 || sizeGuideCompletenessIssues(guide, sizeLabels).length > 0) return null;
  const template = SIZE_GUIDE_TEMPLATES[guide.templateId];
  const fields = template.fields.filter((field) => field.required || guide.rows.some((row) => (row.values[field.key] ?? null) !== null));
  const cell = (value: number | null | undefined) => (value === null || value === undefined ? '—' : formatMeasurement(value));
  const head = fields.map((field) => `${field.label} (${guide.unit})`);
  const sizes = template.layout === 'sizes';
  return {
    title: `${template.label} size guide`,
    columns: sizes ? ['Size', ...head] : head,
    rows: guide.rows.map((row) => [...(sizes ? [row.sizeLabel ?? ''] : []), ...fields.map((field) => cell(row.values[field.key]))]),
    note: [BASIS_NOTE[guide.basis](guide.unit), guide.note].filter((part): part is string => part !== null && part !== '').join(' '),
    source: guide.source.trim(),
  };
}
