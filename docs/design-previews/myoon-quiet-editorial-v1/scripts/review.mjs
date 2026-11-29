/**
 * Screen 1 review run: screenshots of every state, then flow, layout, contrast and axe checks.
 *
 *   node scripts/review.mjs
 *
 * Uses the workspace's existing Vite, Playwright and axe. Nothing is installed.
 */
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { AxeBuilder } from '@axe-core/playwright';
import { chromium } from 'playwright';
import { createServer } from 'vite';

const root = fileURLToPath(new URL('..', import.meta.url));
const out = fileURLToPath(new URL('../screenshots/screen-1/', import.meta.url));
mkdirSync(out, { recursive: true });

const server = await createServer({ configFile: `${root}vite.config.ts`, server: { port: 5191, strictPort: false }, logLevel: 'error' });
await server.listen();
const base = `http://localhost:${server.config.server.port}/`;
const browser = await chromium.launch();
const ok = [];
const bad = [];
const expect = (pass, what) => (pass ? ok : bad).push(what);

const WIDTHS = [
  { name: 'desktop-1440', width: 1440, height: 900 },
  { name: 'desktop-1280', width: 1280, height: 800 },
  { name: 'tablet-768', width: 768, height: 1024 },
  { name: 'mobile-390', width: 390, height: 844 },
  { name: 'mobile-360', width: 360, height: 760 },
];

async function layout(page, label) {
  const r = await page.evaluate(() => {
    const small = [];
    for (const el of document.querySelectorAll('.s1 button, .s1 input, .s1 a')) {
      const b = el.getBoundingClientRect();
      if (b.width === 0 || b.height === 0) continue;
      if (b.height < 43.5) small.push(`${el.tagName.toLowerCase()} "${(el.textContent || el.id).trim().slice(0, 24)}" ${Math.round(b.height)}px`);
    }
    return { overflow: document.documentElement.scrollWidth - window.innerWidth, small };
  });
  expect(r.overflow <= 0, `${label}: no horizontal scroll`);
  expect(r.small.length === 0, `${label}: every control is at least 44px tall${r.small.length ? ` (${r.small.join('; ')})` : ''}`);
}

async function axe(page, label) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa']).analyze();
  expect(results.violations.length === 0, `${label}: axe WCAG A/AA${results.violations.map((v) => ` [${v.id}: ${v.nodes[0]?.target.join(' ')}]`).join('')}`);
}

for (const vp of WIDTHS) {
  const full = vp.width === 1440 || vp.width === 390;
  const context = await browser.newContext({ viewport: { width: vp.width, height: vp.height }, deviceScaleFactor: vp.width < 800 ? 2 : 1, reducedMotion: 'reduce', hasTouch: vp.width < 800 });
  context.setDefaultTimeout(8000);
  const page = await context.newPage();
  page.on('pageerror', (e) => bad.push(`${vp.name}: page error ${e.message}`));
  page.on('console', (m) => m.type() === 'error' && bad.push(`${vp.name}: console ${m.text()}`));
  const shot = (name) => page.screenshot({ path: `${out}${vp.name}-${name}.png`, fullPage: vp.width < 1024 });
  const sim = (value) => page.selectOption('.preview select', value);
  const open = async () => {
    await page.goto(`${base}#/`, { waitUntil: 'networkidle' });
    await page.reload({ waitUntil: 'networkidle' });
    await page.waitForSelector('#mobile');
    await page.evaluate(() => document.fonts.ready);
  };

  try {
    /* ---- Create account ---- */
    await open();
    expect(await page.evaluate(() => document.activeElement === document.body), `${vp.name}: nothing takes focus on load`);
    expect(await page.evaluate(() => [...document.fonts].some((f) => f.family.includes('Manrope') && f.status === 'loaded') && [...document.fonts].some((f) => f.family.includes('Newsreader') && f.status === 'loaded')), `${vp.name}: Manrope and Newsreader loaded`);
    await layout(page, `${vp.name} create`);
    await shot('01-create');
    if (!full) {
      await context.close();
      continue;
    }
    await axe(page, `${vp.name} create`);

    await page.click('button:has-text("Send code")');
    await page.waitForSelector('#mobile-error');
    expect((await page.getAttribute('#mobile', 'aria-invalid')) === 'true', `${vp.name}: empty number is refused and marked invalid`);
    await shot('02-create-error');
    await axe(page, `${vp.name} create error`);

    // Keyboard only from here to the code step.
    await page.focus('#mobile');
    await page.keyboard.type('9876543210');
    expect((await page.inputValue('#mobile')) === '98765 43210', `${vp.name}: number is grouped as typed`);
    await page.keyboard.press('Enter');
    await page.waitForSelector('button[aria-busy="true"]');
    expect(await page.isDisabled('#mobile'), `${vp.name}: number is locked while the code is sent`);
    await shot('03-create-sending');
    await page.waitForSelector('#code');
    expect(await page.evaluate(() => document.activeElement?.id === 'code'), `${vp.name}: focus moves to the code field`);
    expect(await page.locator('.q-note:has-text("No SMS is sent")').isVisible(), `${vp.name}: code step says no SMS is sent`);
    expect(await page.isDisabled('button:has-text("Resend code in")'), `${vp.name}: resend is disabled during the countdown`);
    await page.keyboard.type('111111');
    await page.keyboard.press('Enter');
    await page.waitForSelector('#code-error');
    await layout(page, `${vp.name} code error`);
    await shot('04-code-error');
    await axe(page, `${vp.name} code error`);

    await page.click('button:has-text("Change")');
    await page.waitForSelector('#mobile');
    expect((await page.inputValue('#mobile')) === '98765 43210', `${vp.name}: Change returns to the number, still filled`);
    await page.keyboard.press('Enter');
    await page.waitForSelector('#code');
    await page.fill('#code', '2468');
    await shot('05-code');
    await page.fill('#code', '246810');
    await page.keyboard.press('Enter');
    await page.waitForSelector('#email');
    expect(await page.evaluate(() => document.activeElement?.id === 'email'), `${vp.name}: new account continues to email, focused`);
    expect(await page.locator('.q-summary__state:has-text("Verified in preview")').isVisible(), `${vp.name}: verified state is labelled as preview`);
    await page.keyboard.type('not-an-email');
    await page.keyboard.press('Enter');
    await page.waitForSelector('#email-error');
    await page.fill('#email', 'owner@boutique.example');
    await layout(page, `${vp.name} email`);
    await shot('06-email');
    await axe(page, `${vp.name} email`);
    await page.keyboard.press('Enter');
    await page.waitForSelector('.entry-result');
    expect(((await page.textContent('.entry-form')) ?? '').includes('Business details'), `${vp.name}: a new account continues to business details`);
    expect(await page.evaluate(() => document.activeElement?.id === 'entry-result'), `${vp.name}: focus moves to the result`);
    await shot('07-created');
    await axe(page, `${vp.name} created`);

    /* ---- Creating with a number that already has an account ---- */
    await open();
    await sim('application');
    await page.fill('#mobile', '9876543210');
    await page.click('button:has-text("Send code")');
    await page.fill('#code', '246810');
    await page.click('button:has-text("Verify")');
    await page.waitForSelector('.entry-result');
    const existing = (await page.textContent('.entry-form')) ?? '';
    expect(existing.includes('You already have an account') && existing.includes('/apply/status'), `${vp.name}: an existing number is signed in and sent to application status`);

    /* ---- Sign in ---- */
    await open();
    await page.click('.s1__switch button');
    await page.waitForSelector('h1:has-text("Welcome back.")');
    await layout(page, `${vp.name} sign in`);
    await shot('08-signin');
    await axe(page, `${vp.name} sign in`);
    for (const [value, route] of [
      ['apply', '/apply'],
      ['store', '/s/:storeId'],
      ['stores', '/select-store'],
    ]) {
      await sim(value);
      await page.fill('#mobile', '9876543210');
      await page.click('button:has-text("Send code")');
      await page.fill('#code', '246810');
      await page.click('button:has-text("Verify")');
      await page.waitForSelector('.entry-result');
      expect(((await page.textContent('.entry-route')) ?? '') === route, `${vp.name}: sign-in with "${value}" lands on ${route}`);
      if (value === 'store') await shot('09-signed-in');
      await page.click('button:has-text("Use a different number")');
      await page.waitForSelector('#mobile');
    }
    expect((await page.inputValue('#mobile')) === '' && (await page.locator('h1:has-text("Welcome back.")').isVisible()), `${vp.name}: "Use a different number" clears the number and stays on sign-in`);

    await sim('none');
    await page.fill('#mobile', '9876543210');
    await page.click('button:has-text("Send code")');
    await page.fill('#code', '246810');
    await page.click('button:has-text("Verify")');
    await page.waitForSelector('text=No seller account uses this number.');
    await shot('10-signin-no-account');
    await axe(page, `${vp.name} no account`);
    await page.click('button:has-text("Create an account with this number")');
    await page.waitForSelector('#email');
    expect(await page.locator('h1:has-text("Open your boutique")').isVisible(), `${vp.name}: an unknown number can continue as a new account without re-verifying`);
  } catch (e) {
    bad.push(`${vp.name}: run stopped: ${e.message.split('\n')[0]}`);
  }
  await context.close();
}

/* ---- Contrast of the token pairs in use ---- */
const lum = (hex) => {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const ratio = (a, b) => (Math.max(lum(a), lum(b)) + 0.05) / (Math.min(lum(a), lum(b)) + 0.05);
const contrast = [];
for (const [what, fg, bg, min] of [
  ['text on canvas', '#24242b', '#f6f7f5', 4.5],
  ['text on surface', '#24242b', '#ffffff', 4.5],
  ['secondary text on canvas', '#6b6d75', '#f6f7f5', 4.5],
  ['secondary text on surface', '#6b6d75', '#ffffff', 4.5],
  ['brand link on surface', '#433b88', '#ffffff', 4.5],
  ['button label on brand', '#ffffff', '#433b88', 4.5],
  ['button label on brand hover', '#ffffff', '#352e70', 4.5],
  ['text on lilac note', '#24242b', '#e8e7f1', 4.5],
  ['positive text on surface', '#007a7d', '#ffffff', 4.5],
  ['error text on surface', '#b3261e', '#ffffff', 4.5],
  ['input outline on surface', '#878a93', '#ffffff', 3],
  ['error outline on surface', '#b3261e', '#ffffff', 3],
  ['focus outline on surface', '#433b88', '#ffffff', 3],
  ['focus outline on canvas', '#433b88', '#f6f7f5', 3],
]) {
  const r = ratio(fg, bg);
  contrast.push(`${what}: ${r.toFixed(2)}:1`);
  expect(r >= min, `contrast ${what} ${r.toFixed(2)}:1 (needs ${min}:1)`);
}

await browser.close();
await server.close();
console.log(contrast.join('\n'));
console.log(bad.length === 0 ? `\nAll ${ok.length} checks passed.` : `\n${ok.length} passed, ${bad.length} failed:\n${bad.join('\n')}`);
process.exitCode = bad.length === 0 ? 0 : 1;
