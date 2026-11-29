import { describe, expect, it } from 'vitest';
import {
  SIZE_GUIDE_TEMPLATES,
  SizeGuideSchema,
  changedContentFields,
  convertMeasurement,
  productSizeLabels,
  sizeGuidePublishIssues,
  sizeGuideStructureIssues,
  submissionIssues,
  syncSizeGuideRows,
  toCustomerSizeGuide,
  paise,
  type OfferTerms,
  type ProductContent,
  type SizeGuide,
} from '../src';

const guide = (overrides: Partial<SizeGuide> = {}): SizeGuide => ({
  status: 'chart',
  templateId: 'kurta',
  unit: 'in',
  basis: 'garment',
  rows: [
    { sizeLabel: 'S', values: { chest: 38, length: 40 } },
    { sizeLabel: 'M', values: { chest: 40, length: 41.5 } },
  ],
  hiddenRows: [],
  source: 'Measured by Indigo Loom',
  note: null,
  ...overrides,
});

const content = (overrides: Partial<ProductContent> = {}): ProductContent => ({
  name: 'Kurta',
  description: 'Cotton kurta',
  categoryId: 'kurtas',
  brand: '',
  images: [{ kind: 'placeholder', id: 'img-1', tone: 0, altText: null }],
  hsn: { code: '6206', verification: 'unverified' },
  hasVariants: true,
  variants: [
    { variantId: null, sizeLabel: 'S', colorName: 'Indigo', colorHex: null, sku: 'K-IS', stockQuantity: 2 },
    { variantId: null, sizeLabel: 'M', colorName: 'Indigo', colorHex: null, sku: 'K-IM', stockQuantity: 1 },
    { variantId: null, sizeLabel: 's', colorName: 'Ivory', colorHex: null, sku: 'K-VS', stockQuantity: 0 },
  ],
  baseSku: null,
  baseStockQuantity: null,
  sizeGuide: guide(),
  ...overrides,
});
const offer: OfferTerms = { pricePaise: paise(189900), originalPricePaise: null, isListed: false };

describe('size labels', () => {
  it('uses each size once across colours, in first-seen order', () => {
    expect(productSizeLabels(content())).toEqual(['S', 'M']);
    expect(productSizeLabels(content({ hasVariants: false }))).toEqual([]);
  });
});

describe('templates', () => {
  it('every template has required fields and fits the Customer App table (2–8 columns)', () => {
    for (const template of Object.values(SIZE_GUIDE_TEMPLATES)) {
      expect(template.fields.some((field) => field.required)).toBe(true);
      const columns = template.fields.length + (template.layout === 'sizes' ? 1 : 0);
      expect(columns).toBeGreaterThanOrEqual(2);
      expect(columns).toBeLessThanOrEqual(8);
      expect(new Set(template.fields.map((field) => field.key)).size).toBe(template.fields.length);
    }
  });

  it('has category-specific fields', () => {
    const keys = (id: keyof typeof SIZE_GUIDE_TEMPLATES) => SIZE_GUIDE_TEMPLATES[id].fields.map((field) => field.key);
    expect(keys('shirt')).toEqual(['chest', 'shoulder', 'length', 'sleeve_length']);
    expect(keys('dress')).toEqual(['bust', 'waist', 'length', 'hip']);
    expect(keys('bottom')).toEqual(['waist', 'length', 'hip', 'inseam']);
    expect(SIZE_GUIDE_TEMPLATES.saree.layout).toBe('dimensions');
  });
});

describe('row synchronisation', () => {
  const empty = (v: string) => v === '';
  it('keeps measurements, adds new sizes empty, hides removed sizes that have values, drops empty ones', () => {
    const synced = syncSizeGuideRows(
      'sizes',
      [
        { sizeLabel: 'S', values: { chest: '38' } },
        { sizeLabel: 'M', values: { chest: '' } },
        { sizeLabel: 'XL', values: { chest: '44' } },
      ],
      [],
      ['s', 'L'],
      empty,
    );
    expect(synced.rows).toEqual([
      { sizeLabel: 's', values: { chest: '38' } },
      { sizeLabel: 'L', values: {} },
    ]);
    expect(synced.hiddenRows).toEqual([{ sizeLabel: 'XL', values: { chest: '44' } }]);
  });

  it('restores hidden measurements when the size comes back', () => {
    const synced = syncSizeGuideRows('sizes', [], [{ sizeLabel: 'XL', values: { chest: '44' } }], ['XL'], empty);
    expect(synced).toEqual({ rows: [{ sizeLabel: 'XL', values: { chest: '44' } }], hiddenRows: [] });
  });

  it('a dimensions chart is one row without a size', () => {
    expect(syncSizeGuideRows('dimensions', [], [], ['S', 'M'], empty).rows).toEqual([{ sizeLabel: null, values: {} }]);
  });
});

describe('measurement integrity', () => {
  it('rejects zero, negative, more than one decimal place and implausible values', () => {
    expect(SizeGuideSchema.safeParse(guide({ rows: [{ sizeLabel: 'S', values: { chest: 0 } }] })).success).toBe(false);
    expect(SizeGuideSchema.safeParse(guide({ rows: [{ sizeLabel: 'S', values: { chest: -2 } }] })).success).toBe(false);
    expect(SizeGuideSchema.safeParse(guide({ rows: [{ sizeLabel: 'S', values: { chest: 38.25 } }] })).success).toBe(false);
    expect(sizeGuideStructureIssues(guide({ rows: [{ sizeLabel: 'S', values: { chest: 900 } }] }), ['S'])[0]?.message).toMatch(/from 0.5 to 400 in/);
  });

  it('refuses unknown sizes, duplicate rows, unknown fields and hiding an offered size', () => {
    const labels = ['S', 'M'];
    expect(sizeGuideStructureIssues(guide({ rows: [{ sizeLabel: 'XXL', values: {} }] }), labels)[0]?.message).toMatch(/not one of this product/);
    expect(sizeGuideStructureIssues(guide({ rows: [{ sizeLabel: 'S', values: {} }, { sizeLabel: 's', values: {} }] }), labels)[0]?.message).toMatch(/listed twice/);
    expect(sizeGuideStructureIssues(guide({ rows: [{ sizeLabel: 'S', values: { inseam: 30 } }] }), labels)[0]?.message).toMatch(/not a measurement/);
    expect(sizeGuideStructureIssues(guide({ hiddenRows: [{ sizeLabel: 'M', values: { chest: 1 } }] }), labels)[0]?.message).toMatch(/cannot be hidden/);
    expect(sizeGuideStructureIssues(guide(), labels)).toEqual([]);
  });
});

describe('unit conversion', () => {
  it('converts the numbers, not just the label, to one decimal place', () => {
    expect(convertMeasurement(40, 'in', 'cm')).toBe(101.6);
    expect(convertMeasurement(101.6, 'cm', 'in')).toBe(40);
    expect(convertMeasurement(38.5, 'in', 'in')).toBe(38.5);
  });

  it('converting a converted value drifts, so the editor always converts from the original entry', () => {
    const viaInches = convertMeasurement(convertMeasurement(100, 'cm', 'in'), 'in', 'cm');
    expect(convertMeasurement(100, 'cm', 'in')).toBe(39.4);
    expect(viaInches).toBe(100.1); // the drift a naive toggle would cause
    expect(convertMeasurement(100, 'cm', 'cm')).toBe(100); // back to the original unit: the original value
  });
});

describe('publication rule', () => {
  it('a product with sizes in a size-chart category needs a complete chart', () => {
    expect(sizeGuidePublishIssues(null, 'kurta', ['S'], { requireForSizes: true })[0]?.message).toBe('Add a size guide for this product’s sizes');
    const missing = sizeGuidePublishIssues(guide({ rows: [{ sizeLabel: 'S', values: { chest: 38 } }], source: '' }), 'kurta', ['S', 'M'], { requireForSizes: true });
    expect(missing.map((issue) => issue.message)).toEqual(['Add measurements for size M', 'Enter length for S', 'Say who measured this product']);
    expect(sizeGuidePublishIssues(guide(), 'kurta', ['S', 'M'], { requireForSizes: true })).toEqual([]);
  });

  it('does not require a chart without sizes, for dimensions, or for older approved products', () => {
    expect(sizeGuidePublishIssues(null, 'kurta', [], { requireForSizes: true })).toEqual([]);
    expect(sizeGuidePublishIssues(null, 'saree', [], { requireForSizes: true })).toEqual([]);
    expect(sizeGuidePublishIssues(null, 'kurta', ['S'], { requireForSizes: false })).toEqual([]);
    // ...but a chart that is given must be complete, and match the category.
    expect(sizeGuidePublishIssues(guide({ source: '' }), 'kurta', ['S', 'M'], { requireForSizes: false })).toHaveLength(1);
    expect(sizeGuidePublishIssues(guide(), 'dress', ['S', 'M'], { requireForSizes: true })[0]?.message).toMatch(/does not match/);
  });

  it('submission issues include the size guide only when a template is known', () => {
    expect(submissionIssues(content({ sizeGuide: null }), offer)).toEqual([]);
    expect(submissionIssues(content({ sizeGuide: null }), offer, { sizeGuideTemplate: 'kurta' }).map((i) => i.path)).toEqual(['sizeGuide']);
    expect(submissionIssues(content(), offer, { sizeGuideTemplate: 'kurta' })).toEqual([]);
  });

  it('a size-guide edit is its own change-request field', () => {
    const before = content();
    const after = content({ sizeGuide: guide({ unit: 'cm', rows: [{ sizeLabel: 'S', values: { chest: 96.5, length: 101.6 } }, { sizeLabel: 'M', values: { chest: 101.6, length: 105.4 } }] }) });
    expect(changedContentFields(before, after)).toEqual(['sizeGuide']);
  });
});

describe('Customer App shape', () => {
  it('matches product_size_guides: title, Size + unit columns, string rows, note and source', () => {
    const chart = toCustomerSizeGuide(guide({ note: 'Relaxed fit.' }), ['S', 'M']);
    expect(chart).toEqual({
      title: 'Kurta and tunic size guide',
      columns: ['Size', 'Chest (in)', 'Length (in)'],
      rows: [
        ['S', '38', '40'],
        ['M', '40', '41.5'],
      ],
      note: 'Garment measurements in inches, taken on the product itself. Around-the-body values are full circumferences. Relaxed fit.',
      source: 'Measured by Indigo Loom',
    });
    for (const row of chart?.rows ?? []) expect(row).toHaveLength(chart?.columns.length ?? 0);
  });

  it('shows optional columns only when used, with a dash for gaps, and never hidden rows', () => {
    const chart = toCustomerSizeGuide(
      guide({
        rows: [
          { sizeLabel: 'S', values: { chest: 38, length: 40, sleeve_length: 22 } },
          { sizeLabel: 'M', values: { chest: 40, length: 41 } },
        ],
        hiddenRows: [{ sizeLabel: 'XL', values: { chest: 44 } }],
      }),
      ['S', 'M'],
    );
    expect(chart?.columns).toEqual(['Size', 'Chest (in)', 'Length (in)', 'Sleeve length (in)']);
    expect(chart?.rows[1]).toEqual(['M', '40', '41', '—']);
    expect(JSON.stringify(chart)).not.toContain('XL');
  });

  it('shows nothing rather than an incomplete or unsourced chart', () => {
    expect(toCustomerSizeGuide(null, ['S'])).toBeNull();
    expect(toCustomerSizeGuide(guide({ status: 'not_applicable' }), ['S'])).toBeNull();
    expect(toCustomerSizeGuide(guide({ source: ' ' }), ['S', 'M'])).toBeNull();
    expect(toCustomerSizeGuide(guide(), ['S', 'M', 'L'])).toBeNull();
    // Invalid values never reach customers, not even rounded.
    expect(toCustomerSizeGuide(guide({ rows: [{ sizeLabel: 'S', values: { chest: 38.25, length: 40 } }, { sizeLabel: 'M', values: { chest: 0.1, length: 41 } }] }), ['S', 'M'])).toBeNull();
  });
});
