/**
 * SYNTHETIC CATALOG SEED — development only. Invented products for the seller
 * portal preview. Ids use the `devfx-` prefix. Reviewer notes are fixture text
 * illustrating the proposed moderation flow; MYOON's backend does not moderate
 * anything yet.
 */
import type { CategoryOption, ModerationStatus, SizeGuide } from '@myoon/contracts';

/** Each category names its size-guide template (proposed `categories.size_guide_template`). */
export const FIXTURE_CATEGORIES: readonly CategoryOption[] = [
  { id: 'devfx-kurtas', name: 'Kurtas', sizeGuideTemplateId: 'kurta' },
  { id: 'devfx-sarees', name: 'Sarees', sizeGuideTemplateId: 'saree' },
  { id: 'devfx-dupattas', name: 'Dupattas', sizeGuideTemplateId: 'flat' },
  { id: 'devfx-co-ords', name: 'Co-ord sets', sizeGuideTemplateId: 'coord' },
  { id: 'devfx-shirts', name: 'Shirts', sizeGuideTemplateId: 'shirt' },
  { id: 'devfx-dresses', name: 'Dresses', sizeGuideTemplateId: 'dress' },
  { id: 'devfx-bottoms', name: 'Bottoms', sizeGuideTemplateId: 'bottom' },
  { id: 'devfx-stoles', name: 'Stoles and scarves', sizeGuideTemplateId: 'flat' },
  { id: 'devfx-jackets', name: 'Jackets', sizeGuideTemplateId: 'jacket' },
  { id: 'devfx-tunics', name: 'Tunics', sizeGuideTemplateId: 'kurta' },
  { id: 'devfx-lehengas', name: 'Lehengas', sizeGuideTemplateId: 'lehenga' },
  { id: 'devfx-accessories', name: 'Accessories', sizeGuideTemplateId: null },
  { id: 'devfx-tees', name: 'T-shirts', sizeGuideTemplateId: 'shirt' },
];

export const sizeGuideTemplateOf = (categoryId: string | null) => FIXTURE_CATEGORIES.find((c) => c.id === categoryId)?.sizeGuideTemplateId ?? null;

/** Synthetic measurements for the preview only, labelled as such. Not a brand chart and not a sizing standard. */
const FIXTURE_KURTA_GUIDE: SizeGuide = {
  status: 'chart',
  templateId: 'kurta',
  unit: 'in',
  basis: 'garment',
  rows: [
    { sizeLabel: 'S', values: { chest: 38, length: 42, shoulder: 14.5 } },
    { sizeLabel: 'M', values: { chest: 40, length: 43, shoulder: 15 } },
    { sizeLabel: 'L', values: { chest: 42, length: 44, shoulder: 15.5 } },
  ],
  hiddenRows: [],
  source: 'Measured by Indigo Loom Studio (fixture values)',
  note: null,
};

/** [size, colour, stock]. Stock null means "not entered yet" (drafts only). */
export type SeedVariant = readonly [string | null, string | null, number | null];

export interface CatalogSeed {
  slug: string;
  storeId: string;
  /** 'platform' = owned by the MYOON catalog; the store only sells it. */
  owner: 'store' | 'platform';
  name: string;
  brand?: string;
  category: string | null;
  description: string | null;
  status: ModerationStatus;
  note?: string;
  listed: boolean;
  price: number | null;
  originalPrice?: number;
  hsn: string | null;
  hsnVerified?: boolean;
  images: number;
  variants?: readonly SeedVariant[];
  baseStock?: number | null;
  updatedHoursAgo: number;
  sizeGuide?: SizeGuide;
  /** Fields with a pending change request (approved products only). */
  pendingChange?: readonly ('name' | 'description' | 'images')[];
}

const S = 'devfx-indigo-loom';
const sizes = (colour: string, stock: readonly (number | null)[], labels = ['S', 'M', 'L', 'XL']): SeedVariant[] =>
  stock.map((qty, i) => [labels[i] ?? null, colour, qty]);

const desc = (text: string) => `${text} Synthetic fixture description for the seller portal preview.`;

export const CATALOG_SEED: readonly CatalogSeed[] = [
  { slug: 'handloom-cotton-kurta', storeId: S, owner: 'store', name: 'Handloom cotton kurta', category: 'devfx-kurtas', description: desc('Straight-cut handloom kurta.'), status: 'approved', listed: true, price: 189900, originalPrice: 229900, hsn: '6206', hsnVerified: true, images: 3, variants: sizes('Indigo', [6, 2, 0]), sizeGuide: FIXTURE_KURTA_GUIDE, updatedHoursAgo: 30 },
  { slug: 'chanderi-dupatta', storeId: S, owner: 'store', name: 'Chanderi dupatta', category: 'devfx-dupattas', description: desc('Light chanderi weave.'), status: 'approved', listed: true, price: 129900, hsn: '6214', hsnVerified: true, images: 2, baseStock: 11, updatedHoursAgo: 52 },
  { slug: 'linen-coord-set', storeId: S, owner: 'store', name: 'Linen co-ord set', brand: 'Indigo Loom', category: 'devfx-co-ords', description: desc('Relaxed shirt and trouser set.'), status: 'approved', listed: true, price: 349900, hsn: '6204', hsnVerified: true, images: 4, variants: sizes('Sand', [3, 5, 1]), updatedHoursAgo: 3, pendingChange: ['name', 'description'] },
  { slug: 'kalamkari-printed-saree', storeId: S, owner: 'store', name: 'Kalamkari printed saree', category: 'devfx-sarees', description: desc('Hand-painted kalamkari motifs.'), status: 'approved', listed: true, price: 459900, hsn: '5208', hsnVerified: true, images: 3, baseStock: 0, updatedHoursAgo: 75 },
  { slug: 'block-print-shirt', storeId: S, owner: 'store', name: 'Block-print shirt', category: 'devfx-shirts', description: desc('Hand block-printed cotton shirt.'), status: 'approved', listed: false, price: 159900, hsn: '6205', hsnVerified: true, images: 2, variants: sizes('Rust', [4, 4, 4]), updatedHoursAgo: 120 },
  { slug: 'ikat-midi-dress', storeId: S, owner: 'store', name: 'Ikat midi dress', category: 'devfx-dresses', description: desc('Double ikat midi with pockets.'), status: 'pending_review', listed: false, price: 279900, hsn: '6204', images: 3, variants: sizes('Teal', [2, 3, 2]), updatedHoursAgo: 8 },
  { slug: 'embroidered-potli', storeId: S, owner: 'store', name: 'Embroidered potli bag', category: 'devfx-accessories', description: desc('Drawstring potli with zardozi.'), status: 'approved', listed: true, price: 89900, hsn: '4202', hsnVerified: true, images: 1, baseStock: 2, updatedHoursAgo: 200 },
  { slug: 'mul-cotton-palazzo', storeId: S, owner: 'store', name: 'Mul cotton palazzo', category: 'devfx-bottoms', description: desc('Soft mul cotton, elastic waist.'), status: 'approved', listed: true, price: 99900, hsn: '6204', hsnVerified: true, images: 2, variants: sizes('Ivory', [9, 7, 8]), updatedHoursAgo: 90 },
  { slug: 'ajrakh-wrap-skirt', storeId: S, owner: 'store', name: 'Ajrakh wrap skirt', category: 'devfx-bottoms', description: null, status: 'draft', listed: false, price: 149900, hsn: null, images: 1, variants: [['S', 'Indigo', null], ['M', 'Indigo', null], ['S', 'Madder', null]], updatedHoursAgo: 1 },
  { slug: 'bandhani-stole', storeId: S, owner: 'store', name: 'Bandhani stole', category: 'devfx-stoles', description: desc('Tie-dyed bandhani stole.'), status: 'rejected', note: 'The photos show a different colour from the colour names. Add a photo for each colour or rename the colours, then submit again.', listed: false, price: 119900, hsn: '6214', images: 1, variants: [[null, 'Red', 4], [null, 'Yellow', 3]], updatedHoursAgo: 26 },
  { slug: 'zari-border-saree', storeId: S, owner: 'store', name: 'Zari border saree', category: 'devfx-sarees', description: desc('Silk-cotton saree with zari border.'), status: 'suspended', note: 'Hidden from customers while MYOON checks a report that the zari work differs from the photos. MYOON support will contact you.', listed: true, price: 899900, hsn: '5007', hsnVerified: true, images: 3, baseStock: 1, updatedHoursAgo: 48 },
  { slug: 'embroidered-yoke-kurta', storeId: S, owner: 'store', name: 'Hand-embroidered yoke kurta', category: 'devfx-kurtas', description: desc('Kurta with embroidered yoke.'), status: 'approved', listed: true, price: 229900, hsn: '6206', hsnVerified: true, images: 2, variants: sizes('White', [3, 4, 2, 1]), updatedHoursAgo: 140 },
  { slug: 'quilted-cotton-jacket', storeId: S, owner: 'store', name: 'Quilted cotton jacket', category: 'devfx-jackets', description: desc('Reversible quilted jacket.'), status: 'approved', listed: true, price: 289900, hsn: '6202', hsnVerified: true, images: 2, variants: [['M', 'Navy', 2], ['L', 'Navy', 0]], updatedHoursAgo: 160 },
  { slug: 'cotton-lounge-set', storeId: S, owner: 'store', name: 'Cotton lounge set', category: null, description: null, status: 'draft', listed: false, price: null, hsn: null, images: 0, variants: [], updatedHoursAgo: 5 },
  { slug: 'tie-dye-scarf', storeId: S, owner: 'store', name: 'Tie-dye scarf', category: 'devfx-stoles', description: desc('Lightweight tie-dye scarf.'), status: 'approved', listed: true, price: 59900, hsn: '6214', hsnVerified: true, images: 2, variants: [[null, 'Blue', 12], [null, 'Pink', 8]], updatedHoursAgo: 300 },
  { slug: 'gota-patti-lehenga', storeId: S, owner: 'store', name: 'Gota patti lehenga', category: 'devfx-lehengas', description: desc('Festive lehenga with gota patti.'), status: 'pending_review', listed: false, price: 1299900, hsn: '6204', images: 4, variants: sizes('Rose', [1, 1]), updatedHoursAgo: 20 },
  { slug: 'linen-trousers', storeId: S, owner: 'store', name: 'Linen trousers', category: 'devfx-bottoms', description: desc('Straight linen trousers.'), status: 'approved', listed: true, price: 179900, hsn: '6203', hsnVerified: true, images: 2, variants: sizes('Olive', [5, 5, 3], ['30', '32', '34']), updatedHoursAgo: 220 },
  { slug: 'jamdani-dupatta', storeId: S, owner: 'store', name: 'Jamdani dupatta', category: 'devfx-dupattas', description: desc('Handwoven jamdani.'), status: 'approved', listed: true, price: 249900, hsn: '6214', hsnVerified: true, images: 1, baseStock: 4, updatedHoursAgo: 260 },
  { slug: 'printed-tunic', storeId: S, owner: 'store', name: 'Printed tunic', category: 'devfx-tunics', description: desc('A-line printed tunic.'), status: 'rejected', note: 'HSN 6211 does not look right for this tunic. Check the code with your accountant and submit again.', listed: false, price: 109900, hsn: '6211', images: 2, variants: sizes('Green', [5, 5, 5]), updatedHoursAgo: 60 },
  { slug: 'kantha-jacket', storeId: S, owner: 'store', name: 'Kantha jacket', category: 'devfx-jackets', description: desc('Kantha-stitched jacket.'), status: 'approved', listed: true, price: 329900, hsn: '6202', hsnVerified: true, images: 3, variants: sizes('Multi', [1, 2]), updatedHoursAgo: 180 },
  { slug: 'myoon-basics-cotton-tee', storeId: S, owner: 'platform', name: 'MYOON Basics cotton tee', brand: 'MYOON Basics', category: 'devfx-tees', description: desc('Platform catalog item sold by several boutiques.'), status: 'approved', listed: true, price: 49900, hsn: '6109', hsnVerified: true, images: 2, variants: [['S', 'White', 10], ['M', 'White', 10], ['M', 'Black', 6]], updatedHoursAgo: 400 },
  { slug: 'silk-blend-saree', storeId: S, owner: 'store', name: 'Silk-blend saree', category: 'devfx-sarees', description: desc('Silk-blend saree with woven pallu.'), status: 'approved', listed: false, price: 599900, hsn: '5007', hsnVerified: true, images: 2, baseStock: 3, updatedHoursAgo: 330 },
  { slug: 'chikankari-kurta', storeId: S, owner: 'store', name: 'Chikankari kurta', category: 'devfx-kurtas', description: desc('Lucknowi chikankari on mul.'), status: 'draft', listed: false, price: 199900, hsn: '6206', images: 1, variants: [['S', 'White', null], ['M', 'White', 4]], updatedHoursAgo: 12 },
  { slug: 'organza-dupatta', storeId: S, owner: 'store', name: 'Organza dupatta', category: 'devfx-dupattas', description: desc('Sheer organza with scalloped edge.'), status: 'approved', listed: true, price: 179900, hsn: '6214', hsnVerified: true, images: 2, baseStock: 6, updatedHoursAgo: 240 },

  { slug: 'silk-blend-stole', storeId: 'devfx-kora-threads', owner: 'store', name: 'Silk-blend stole', category: 'devfx-stoles', description: desc('Silk-blend stole.'), status: 'approved', listed: true, price: 149900, hsn: '6214', hsnVerified: true, images: 1, baseStock: 6, updatedHoursAgo: 70 },
  { slug: 'khadi-nehru-jacket', storeId: 'devfx-kora-threads', owner: 'store', name: 'Khadi Nehru jacket', category: 'devfx-jackets', description: desc('Khadi bandhgala jacket.'), status: 'approved', listed: true, price: 259900, hsn: '6203', hsnVerified: true, images: 2, variants: sizes('Charcoal', [1, 0, 3]), updatedHoursAgo: 110 },
  { slug: 'kora-linen-shirt', storeId: 'devfx-kora-threads', owner: 'store', name: 'Kora linen shirt', category: 'devfx-shirts', description: null, status: 'draft', listed: false, price: 169900, hsn: null, images: 0, variants: sizes('Natural', [null, null]), updatedHoursAgo: 4 },

  { slug: 'cotton-tunic-draft', storeId: 'devfx-sutra-lane', owner: 'store', name: 'Cotton tunic', category: 'devfx-tunics', description: null, status: 'draft', listed: false, price: 119900, hsn: null, images: 0, baseStock: 5, updatedHoursAgo: 30 },

  { slug: 'mira-handloom-saree', storeId: 'devfx-mira-handloom', owner: 'store', name: 'Mira handloom saree', category: 'devfx-sarees', description: desc('Handloom cotton saree.'), status: 'approved', listed: true, price: 389900, hsn: '5208', hsnVerified: true, images: 2, baseStock: 3, updatedHoursAgo: 500 },
  { slug: 'mira-cotton-dupatta', storeId: 'devfx-mira-handloom', owner: 'store', name: 'Mira cotton dupatta', category: 'devfx-dupattas', description: desc('Cotton dupatta.'), status: 'draft', listed: false, price: 79900, hsn: '6214', images: 1, baseStock: 8, updatedHoursAgo: 90 },
];
