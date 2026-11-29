/**
 * Walks the whole flow from an empty application (as a keyboard-and-touch user would), then
 * runs axe-core (WCAG 2 A/AA) on every screen at mobile and desktop widths.
 *
 *   node scripts/verify.mjs
 */
import { fileURLToPath } from 'node:url';
import { AxeBuilder } from '@axe-core/playwright';
import { chromium } from 'playwright';
import { createServer } from 'vite';

const root = fileURLToPath(new URL('..', import.meta.url));
const server = await createServer({ configFile: `${root}vite.config.ts`, server: { port: 5198, strictPort: false }, logLevel: 'error' });
await server.listen();
const base = `http://localhost:${server.config.server.port}/`;
const browser = await chromium.launch();
const log = [];
const fail = [];
const expect = (ok, what) => (ok ? log.push(`ok   ${what}`) : fail.push(`FAIL ${what}`));

/* ---------------- Walkthrough at 390px ---------------- */
try {
  const context = await browser.newContext({ viewport: { width: 390, height: 844 }, reducedMotion: 'reduce', hasTouch: true });
  context.setDefaultTimeout(8000);
  const page = await context.newPage();
  page.on('pageerror', (e) => fail.push(`pageerror ${e.message}`));
  page.on('console', (m) => m.type() === 'error' && fail.push(`console ${m.text()}`));
  const next = () => page.click('.actions__next');
  const title = () => page.textContent('.step-head__title');
  const atStep = (n) => page.waitForFunction((x) => location.hash.startsWith(`#/step/${x}`), n);

  await page.goto(`${base}#/step/5`);
  await atStep(1);
  expect(true, 'deep link to a later step redirects to step 1');

  await next();
  expect((await page.locator('.errorsummary li').count()) === 3, 'step 1 empty: three errors summarised');
  await page.waitForTimeout(100);
  expect(await page.evaluate(() => document.activeElement?.classList.contains('errorsummary')), 'error summary receives focus');
  await page.fill('#mobile', '9876543210');
  await page.click('#send-code');
  await page.waitForSelector('#otp');
  await page.fill('#otp', '111111');
  await page.click('text=Confirm number');
  await page.waitForSelector('#otp-error');
  expect(true, 'wrong OTP is rejected with a message');
  await page.fill('#otp', '246810');
  await page.click('text=Confirm number');
  await page.waitForSelector('text=Confirmed');
  await page.fill('#email', 'owner@example.in');
  await page.check('#terms');
  await next();
  await atStep(2);
  await page.waitForSelector('h1:has-text("Tell us about your business")');
  expect((await title()).includes('business'), 'step 2 reached');

  await next();
  expect((await page.locator('.errorsummary li').count()) === 1, 'step 2: route choice required');
  await page.click('label[for="gstRoute-gst"]');
  await page.fill('#gstin', '33AAKCS1234F1ZX');
  expect(await page.locator('text=Check digit does not match').isVisible(), 'GSTIN with a wrong check digit is flagged');
  await page.fill('#gstin', '33AAKCS1234F1ZP');
  expect(await page.locator('text=Format and check digit look right').isVisible(), 'valid GSTIN format recognised');
  expect(await page.locator('.checks >> text=Verification pending').isVisible(), 'GSTIN still shown as verification pending');
  await page.click('label[for="gstRoute-non_gst"]');
  expect(await page.locator('#pan').isVisible(), 'non-GST branch shows PAN fields');
  await page.click('label[for="gstRoute-gst"]');
  await page.fill('#legalName', 'Sample Threads LLP');
  await next();
  await atStep(3);

  await page.fill('#storeName', 'Sample Threads');
  expect((await page.textContent('.storecard__name')) === 'Sample Threads', 'boutique preview updates live with the name');
  expect((await page.locator('.storecard svg text').first().textContent()) === 'Sample Threads', 'shopfront sign carries the boutique name');
  await page.fill('#ownerName', 'Asha Rao');
  await page.selectOption('#businessType', 'llp');
  await page.click('label[for="group-streetwear"]');
  await page.fill('#description', 'Too short');
  await next();
  expect(await page.locator('#description-error').isVisible(), 'short description rejected');
  await page.fill('#description', 'Streetwear and sneakers from independent Indian labels, restocked weekly.');
  await next();
  await atStep(4);

  expect((await page.inputValue('#stateCode')) === '33' && (await page.isDisabled('#stateCode')), 'state locked to the GSTIN state');
  await page.fill('#addressLine1', 'A'.repeat(200));
  await page.fill('#landmark', 'B'.repeat(60));
  await page.fill('#city', 'Chennai');
  await page.fill('#postalCode', '600004');
  await next();
  const summary4 = (await page.textContent('.errorsummary')) ?? '';
  expect(summary4.includes('at most 240'), '240-character address limit enforced');
  expect(summary4.includes('Place the pin'), 'map pin required');
  await page.fill('#addressLine1', '14 Kutchery Road');
  await page.fill('#landmark', '');
  await page.focus('#pin');
  await page.keyboard.press('ArrowRight');
  expect(await page.locator('text=Pin placed, not verified').isVisible(), 'pin placed by keyboard, labelled not verified');
  await page.fill('input[aria-label="Monday, opens at"]', '18:00');
  await page.fill('input[aria-label="Monday, closes at"]', '02:00');
  expect(await page.locator('text=Closes 2 am the next day').isVisible(), 'overnight interval recognised');
  await page.fill('input[aria-label="Tuesday, opens at"]', '01:00');
  await next();
  expect(await page.locator('#hours-error').isVisible(), 'overnight overlap with the next day rejected');
  await page.fill('input[aria-label="Tuesday, opens at"]', '10:00');
  await next();
  await atStep(5);

  await page.fill('#holder', 'Sample Threads LLP');
  await page.fill('#account', '000012345678');
  await page.fill('#confirm', '000012345679');
  await page.fill('#ifsc', 'MYON0001234');
  await next();
  expect(await page.locator('#confirm-error').isVisible(), 'mismatched account numbers rejected');
  await page.fill('#confirm', '000012345678');
  expect((await page.getAttribute('#account', 'type')) === 'password', 'account number masked by default');
  await next();
  await atStep(6);

  const stored = await page.evaluate(() => sessionStorage.getItem('myoon-onboarding-preview-v1') ?? '');
  expect(stored.includes('Sample Threads') && !stored.includes('000012345678') && !stored.includes('MYON0001234'), 'saved draft holds the profile but no bank details');
  const summaries = (await page.textContent('.summaries')) ?? '';
  expect(summaries.includes('5678') && !summaries.includes('000012345678'), 'review shows the account masked');
  expect((await page.locator('.terms__tbd').count()) === 4, 'four commercial terms marked To be finalized');
  await next();
  expect((await page.locator('.errorsummary li').count()) === 2, 'agreement and signature required');
  await page.check('#agreement');
  await page.fill('#signatureTyped', 'Asha Rao');
  await next();
  await atStep(7);
  await page.waitForSelector('h1:has-text("Welcome to MYOON")');
  expect((await title()).includes('Welcome'), 'submitted state reached');
  expect(await page.locator('.hero-done >> text=Under review').first().isVisible(), 'application shown as under review');

  await page.goto(`${base}#/step/3`);
  await page.reload();
  await atStep(7);
  expect(true, 'after reload the submitted application stays locked: step 3 redirects to step 7');
  await page.click('button:has-text("Start a draft")');
  await page.fill('#productName', 'Graphic tee');
  await page.selectOption('#productGroup', 'streetwear');
  await page.fill('#productPrice', '1499');
  await page.click('text=Save draft in this preview');
  expect(await page.locator('text=not published').isVisible(), 'product draft saved and labelled not published');
  expect(await page.locator('button:has-text("Set stock")').isEnabled(), 'inventory unlocks after the first draft');
  await context.close();
} catch (e) {
  fail.push(`walkthrough stopped: ${e.message.split('\n')[0]}`);
}

/* ---------------- axe on every screen ---------------- */
for (const vp of [
  { name: 'mobile-390', width: 390, height: 844 },
  { name: 'desktop-1440', width: 1440, height: 900 },
]) {
  const context = await browser.newContext({ viewport: vp, reducedMotion: 'reduce' });
  const targets = [...[1, 2, 3, 4, 5, 6, 7].map((n) => `/step/${n}?demo=1`), '/step/1'];
  for (const hash of targets) {
    const page = await context.newPage();
    await page.goto(`${base}#${hash}`);
    await page.waitForSelector('.step-head__title');
    await page.evaluate(() => document.fonts.ready);
    if (hash === '/step/1') await page.click('.actions__next'); // error state
    const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa']).analyze();
    if (results.violations.length === 0) log.push(`ok   axe ${vp.name} ${hash}`);
    for (const v of results.violations) fail.push(`FAIL axe ${vp.name} ${hash}: ${v.id} (${v.nodes.length}) ${v.nodes[0]?.target.join(' ')} :: ${v.nodes[0]?.failureSummary?.split('\n')[1]?.trim() ?? ''}`);
    await page.close();
  }
  await context.close();
}

await browser.close();
await server.close();
console.log(log.join('\n'));
console.log(fail.length === 0 ? `\nAll ${log.length} checks passed.` : `\n${fail.length} problem(s):\n${fail.join('\n')}`);
process.exitCode = fail.length === 0 ? 0 : 1;
