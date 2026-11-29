/**
 * Renders every screen at the five review widths, saves screenshots and reports layout checks:
 * document-level horizontal overflow, controls under 44px, and console errors.
 *
 *   node scripts/capture.mjs            all widths, sample-filled screens + key states
 *
 * Uses the workspace's existing Vite and Playwright. Nothing is installed.
 */
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';
import { createServer } from 'vite';

const root = fileURLToPath(new URL('..', import.meta.url));
const out = fileURLToPath(new URL('../screenshots/', import.meta.url));
mkdirSync(out, { recursive: true });

const WIDTHS = [
  { name: 'desktop-1440', width: 1440, height: 900 },
  { name: 'desktop-1280', width: 1280, height: 800 },
  { name: 'tablet-768', width: 768, height: 1024 },
  { name: 'mobile-390', width: 390, height: 844 },
  { name: 'mobile-360', width: 360, height: 760 },
];
const SCREENS = ['account', 'business', 'boutique', 'location', 'bank', 'review', 'getting-started'];

const server = await createServer({ configFile: `${root}vite.config.ts`, server: { port: 5199, strictPort: false }, logLevel: 'error' });
await server.listen();
const base = `http://localhost:${server.config.server.port}/`;
const browser = await chromium.launch();
const problems = [];

async function check(page, label) {
  const result = await page.evaluate(() => {
    const doc = document.documentElement;
    const small = [];
    for (const el of document.querySelectorAll('button, select, input:not([type=checkbox]):not([type=radio]), textarea, .chip, .choice, .segmented__opt')) {
      const r = el.getBoundingClientRect();
      if (r.width === 0 || r.height === 0) continue;
      const style = getComputedStyle(el);
      if (style.visibility === 'hidden' || style.pointerEvents === 'none' || Number(style.opacity) === 0) continue;
      if (r.height < 43.5) small.push(`${el.tagName.toLowerCase()}.${el.className.toString().split(' ')[0]} ${Math.round(r.height)}px "${(el.textContent || el.getAttribute('aria-label') || '').trim().slice(0, 30)}"`);
    }
    return { overflow: doc.scrollWidth - window.innerWidth, small };
  });
  if (result.overflow > 0) problems.push(`${label}: horizontal overflow ${result.overflow}px`);
  for (const s of result.small) problems.push(`${label}: small target ${s}`);
}

// Below 1024px the action bar is sticky to the viewport bottom. Growing the viewport to the
// document height puts it where a reader reaches it: at the end of the page.
async function shoot(page, path) {
  const vp = page.viewportSize();
  if (vp && vp.width < 1024) {
    const height = await page.evaluate(() => document.documentElement.scrollHeight);
    await page.setViewportSize({ width: vp.width, height });
    await page.screenshot({ path });
    await page.setViewportSize(vp);
  } else await page.screenshot({ path, fullPage: true });
}

async function open(context, hash) {
  const page = await context.newPage();
  page.on('console', (m) => m.type() === 'error' && problems.push(`console: ${m.text()}`));
  page.on('pageerror', (e) => problems.push(`pageerror: ${e.message}`));
  await page.goto(`${base}#${hash}`);
  await page.waitForSelector('.step-head__title');
  await page.evaluate(() => document.fonts.ready);
  return page;
}

for (const vp of WIDTHS) {
  const context = await browser.newContext({ viewport: { width: vp.width, height: vp.height }, deviceScaleFactor: vp.width < 800 ? 2 : 1, reducedMotion: 'reduce' });

  for (let n = 1; n <= 7; n += 1) {
    const page = await open(context, `/step/${n}?demo=1`);
    const label = `${vp.name}-${n}-${SCREENS[n - 1]}`;
    await check(page, label);
    await shoot(page, `${out}${label}.png`);
    await page.close();
  }

  // Key states, at the two widths the review deliverable asks for.
  if (vp.width === 1440 || vp.width === 390) {
    let page = await open(context, '/step/1');
    await shoot(page, `${out}${vp.name}-state-1-empty.png`);
    await page.fill('#mobile', '9876543210');
    await page.click('#send-code');
    await page.waitForSelector('#otp');
    await page.fill('#otp', '2468');
    await check(page, `${vp.name}-state-otp`);
    await shoot(page, `${out}${vp.name}-state-1-otp.png`);
    await page.close();

    page = await open(context, '/step/2?demo=1');
    await page.click('label[for="gstRoute-non_gst"]');
    await page.click('.actions__next');
    await page.waitForSelector('.errorsummary');
    await check(page, `${vp.name}-state-non-gst`);
    await shoot(page, `${out}${vp.name}-state-2-non-gst-errors.png`);
    await page.close();

    page = await open(context, '/step/6?demo=1');
    await page.click('label[for="sig-draw"]');
    const box = await page.locator('.sigpad__canvas').boundingBox();
    if (box) {
      await page.mouse.move(box.x + 40, box.y + 90);
      await page.mouse.down();
      for (let i = 0; i <= 40; i += 1) await page.mouse.move(box.x + 40 + i * 5, box.y + 90 + Math.sin(i / 3) * 28 - i * 0.4);
      await page.mouse.up();
    }
    await page.evaluate(() => window.scrollTo(0, 0));
    await shoot(page, `${out}${vp.name}-state-6-drawn-signature.png`);
    await page.close();
  }
  await context.close();
}

await browser.close();
await server.close();
console.log(problems.length === 0 ? 'No layout problems found.' : `Problems:\n${[...new Set(problems)].join('\n')}`);
