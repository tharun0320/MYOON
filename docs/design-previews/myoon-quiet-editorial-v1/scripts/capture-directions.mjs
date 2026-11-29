/**
 * The three layout directions, first state, at desktop and phone widths.
 *   node scripts/capture-directions.mjs
 */
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';
import { createServer } from 'vite';

const root = fileURLToPath(new URL('..', import.meta.url));
const out = fileURLToPath(new URL('../screenshots/directions/', import.meta.url));
mkdirSync(out, { recursive: true });
const server = await createServer({ configFile: `${root}vite.config.ts`, server: { port: 5190, strictPort: false }, logLevel: 'error' });
await server.listen();
const base = `http://localhost:${server.config.server.port}/`;
const browser = await chromium.launch();
const fonts = new Set();
for (const vp of [
  { name: 'desktop-1440', width: 1440, height: 900, scale: 1 },
  { name: 'mobile-390', width: 390, height: 844, scale: 2 },
]) {
  const context = await browser.newContext({ viewport: { width: vp.width, height: vp.height }, deviceScaleFactor: vp.scale, reducedMotion: 'reduce' });
  for (const d of ['a', 'b', 'c']) {
    const page = await context.newPage();
    page.on('pageerror', (e) => console.log('pageerror', e.message));
    page.on('console', (m) => m.type() === 'error' && console.log('console', m.text()));
    await page.goto(`${base}#/${d}`, { waitUntil: 'networkidle' });
    await page.waitForSelector('#mobile');
    await page.evaluate(() => document.fonts.ready);
    for (const f of await page.evaluate(() => [...document.fonts].filter((x) => x.status === 'loaded').map((x) => x.family))) fonts.add(f);
    await page.screenshot({ path: `${out}${d}-${vp.name}.png`, fullPage: vp.width < 1024 });
    await page.close();
  }
  await context.close();
}
await browser.close();
await server.close();
console.log('fonts loaded:', [...fonts].join(', ') || 'none');
