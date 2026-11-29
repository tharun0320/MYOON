import blockPrintShirt from './demo-thumbs/block-print-shirt.jpg';
import chanderiDupatta from './demo-thumbs/chanderi-dupatta.jpg';
import embroideredPotli from './demo-thumbs/embroidered-potli.jpg';
import embroideredYokeKurta from './demo-thumbs/embroidered-yoke-kurta.jpg';
import handloomCottonKurta from './demo-thumbs/handloom-cotton-kurta.jpg';
import jamdaniDupatta from './demo-thumbs/jamdani-dupatta.jpg';
import kalamkariPrintedSaree from './demo-thumbs/kalamkari-printed-saree.jpg';
import khadiNehruJacket from './demo-thumbs/khadi-nehru-jacket.jpg';
import linenCoordSet from './demo-thumbs/linen-coord-set.jpg';
import miraHandloomSaree from './demo-thumbs/mira-handloom-saree.jpg';
import organzaDupatta from './demo-thumbs/organza-dupatta.jpg';
import quiltedCottonJacket from './demo-thumbs/quilted-cotton-jacket.jpg';
import silkBlendStole from './demo-thumbs/silk-blend-stole.jpg';

const DEMO_THUMBNAILS: Readonly<Record<string, string>> = {
  'devfx-block-print-shirt': blockPrintShirt,
  'devfx-chanderi-dupatta': chanderiDupatta,
  'devfx-embroidered-potli': embroideredPotli,
  'devfx-embroidered-yoke-kurta': embroideredYokeKurta,
  'devfx-handloom-cotton-kurta': handloomCottonKurta,
  'devfx-jamdani-dupatta': jamdaniDupatta,
  'devfx-kalamkari-printed-saree': kalamkariPrintedSaree,
  'devfx-khadi-nehru-jacket': khadiNehruJacket,
  'devfx-linen-coord-set': linenCoordSet,
  'devfx-mira-handloom-saree': miraHandloomSaree,
  'devfx-organza-dupatta': organzaDupatta,
  'devfx-quilted-cotton-jacket': quiltedCottonJacket,
  'devfx-silk-blend-stole': silkBlendStole,
};

/**
 * Local synthetic preview images for fixture mode only. Returns null when a product has no
 * demo thumbnail so fallback tiles can still be exercised and verified.
 */
export function getFixtureDemoThumbnail(productId: string): string | null {
  return DEMO_THUMBNAILS[productId] ?? null;
}
