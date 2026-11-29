import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Locator, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFixturePreview, storeNav } from './helpers';

const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const SUTRA = 'devfx-sutra-lane';
const MIRA = 'devfx-mira-handloom';
const OWNER = /Owner of several stores/;
const STAFF = /Counter staff/;
const PACKING = 'Packing status question';
const EXCEPTIONAL = 'Damaged item in a delivered order';
const FINANCE = 'Settlement reference question';
const PRIVATE = 'Store approval guidance';
const FOREIGN_ORDER = 'MY-20261112-FX14';
const MULTI_ITEM_ORDER = 'MY-20261112-FX10';
const RESPONSIVE_SIZES = [
  [1920, 1080], [1440, 900], [1366, 768], [1280, 800], [1200, 800],
  [1100, 800], [1024, 768], [768, 1024], [390, 844], [360, 800],
] as const;

const support = (store = INDIGO) => `/s/${store}/support`;
const main = (page: Page) => page.getByRole('main');
const heading = (page: Page, name: string | RegExp) => main(page).getByRole('heading', { level: 1, name });
const ticket = (page: Page, subject: string) => main(page).getByRole('link').filter({ hasText: subject });
const storeOverview = (page: Page) => page.getByRole('heading', { level: 1, name: 'Store overview' });
const newRequest = (page: Page) => main(page).getByRole('link', { name: /Create a support request/i }).first();
const category = (page: Page) => main(page).getByLabel('Category', { exact: true });
const subject = (page: Page) => main(page).getByLabel('Subject', { exact: true });
const description = (page: Page) => main(page).getByLabel('Description', { exact: true });
const submit = (page: Page) => main(page).getByRole('button', { name: /Submit(?:ting)? request/i });
const reply = (page: Page) => main(page).getByLabel('Your reply');
const addReply = (page: Page) => main(page).getByRole('button', { name: /Add(?:ing)? reply/i });
const sellerMessage = (page: Page, text: string) => main(page).getByRole('region', { name: 'Conversation' })
  .locator('li[data-actor="seller"]').getByText(text, { exact: true });
const scenario = (page: Page) => page.getByLabel('Data state');

async function openSupport(page: Page, store = INDIGO, persona = OWNER) {
  await enterAs(page, persona);
  await page.goto(support(store));
  await expect(heading(page, 'Help & support')).toBeVisible();
}

async function openViaStoreNav(page: Page) {
  const more = storeNav(page).getByRole('button', { name: 'More', exact: true });
  if (await more.isVisible()) {
    await expect(page.locator('.mobile-nav .mobile-nav__link')).toHaveCount(5);
    await expect(storeNav(page).getByRole('link', { name: 'Help & Support' })).toHaveCount(0);
    await more.click();
  }
  await expect(page.getByRole('link', { name: /Returns and Refunds/ })).toHaveCount(0);
  const link = page.getByRole('link', { name: 'Help & Support', exact: true });
  await expect(link).toBeVisible();
  await link.click();
  await expect(heading(page, 'Help & support')).toBeVisible();
}

async function openCreate(page: Page) {
  await newRequest(page).click();
  await expect(heading(page, 'Create a support request')).toBeVisible();
}

async function fillRequest(page: Page, label: string, title: string, body: string) {
  await category(page).selectOption({ label });
  await subject(page).fill(title);
  await description(page).fill(body);
}

async function followTicket(page: Page, name: string) {
  const link = ticket(page, name);
  const href = await link.getAttribute('href');
  expect(href).toMatch(/\/support\/[^/]+$/);
  await link.click();
  await expect(heading(page, name)).toBeVisible();
  if (href === null) throw new Error('Expected a store-scoped ticket link');
  return href;
}

/** Preserve the fixture instance to test SPA transitions and in-memory state. */
async function navigateInApp(page: Page, target: string) {
  await page.evaluate((url) => {
    window.history.pushState({}, '', url);
    window.dispatchEvent(new PopStateEvent('popstate'));
  }, target);
}

/** Set a failure for the next fixture operation without refreshing already-rendered queries. */
async function setNextDataScenario(page: Page, value: 'error' | 'slow' | 'ready') {
  await page.evaluate((next) => {
    window.sessionStorage.setItem('myoon.seller.fixture.scenario', next);
  }, value);
}

async function switchStore(page: Page, name: RegExp) {
  await page.getByRole('button', { name: /Switch store/ }).click();
  await page.getByRole('link', { name }).click();
  await expect(storeOverview(page)).toBeVisible();
}

async function signOut(page: Page) {
  await page.getByRole('button', { name: 'Sign out', exact: true }).click();
  await expect(page).toHaveURL(/\/sign-in$/);
}

async function expectNoAxeViolations(page: Page) {
  const { violations } = await new AxeBuilder({ page })
    .withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'])
    .analyze();
  expect(violations.map(({ id, nodes }) => ({ id, targets: nodes.map(({ target }) => target) }))).toEqual([]);
}

async function describedText(field: Locator) {
  return field.evaluate((input) => (input.getAttribute('aria-describedby') ?? '')
    .split(/\s+/)
    .map((id) => document.getElementById(id)?.textContent.trim())
    .filter(Boolean)
    .join(' '));
}

async function expectFits(page: Page, check: Locator) {
  const bounds = await check.boundingBox();
  const viewport = page.viewportSize();
  if (bounds === null || viewport === null) throw new Error('Expected a rendered control and viewport');
  expect(bounds.x).toBeGreaterThanOrEqual(-1);
  expect(bounds.x + bounds.width).toBeLessThanOrEqual(viewport.width + 1);
}

async function expectMobileClearance(page: Page, control: Locator) {
  const nav = page.locator('.mobile-nav');
  if (!(await nav.isVisible())) return;
  await expect(nav.locator('.mobile-nav__link')).toHaveCount(5);
  await page.evaluate(() => {
    window.scrollTo(0, document.documentElement.scrollHeight);
  });
  await expect.poll(async () => {
    const [item, bar] = await Promise.all([control.boundingBox(), nav.boundingBox()]);
    return item !== null && bar !== null && item.y >= 0 && item.y + item.height <= bar.y + 1;
  }, { message: 'the final support control should clear the fixed mobile navigation' }).toBe(true);
}

test('Help & Support opens from the authorized portal navigation', async ({ page }) => {
  await enterAs(page, OWNER);
  await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
  await expect(storeOverview(page)).toBeVisible();
  await openViaStoreNav(page);
  await expect(page).toHaveURL(new RegExp(`${support()}$`));
});

test('searches help, opens an FAQ with the keyboard and offers authorized guidance', async ({ page }) => {
  await openSupport(page);
  await expect(main(page).getByRole('heading', { name: /Popular topics/i })).toBeVisible();
  await expect(main(page).getByRole('heading', { name: /Help categories/i })).toBeVisible();
  const faq = main(page).locator('summary').filter({ hasText: 'Where can I find an order reference?' });
  await faq.focus();
  await expect(faq).toBeFocused();
  await faq.press('Enter');
  await expect(faq.locator('..')).toHaveAttribute('open', '');
  await expect(main(page).getByRole('link', { name: 'Open orders' })).toHaveAttribute('href', `/s/${INDIGO}/orders`);
  await faq.press('Space');
  await expect(faq.locator('..')).not.toHaveAttribute('open');
  const search = main(page).getByLabel('Search help');
  await search.fill('order reference');
  const results = main(page).getByRole('region', { name: 'Search results' });
  await expect(results.getByText('Where can I find an order reference?')).toBeVisible();
  await search.fill('zz-no-help-topic');
  await expect(results.getByText('No matching help topics', { exact: true })).toBeVisible();
  await expect(page).toHaveURL(new RegExp(`${support()}$`));
  await results.getByRole('button', { name: 'Clear help search' }).click();
  await expect(search).toBeFocused();
  await main(page).getByRole('button', { name: 'Find an order reference' }).click();
  await expect(results.getByRole('heading', { name: 'Search results' })).toBeFocused();
  await results.getByRole('button', { name: 'Clear help search' }).click();
  const paymentCategory = main(page).getByRole('button', { name: 'Payments and settlements', exact: true });
  await paymentCategory.click();
  await expect(paymentCategory).toHaveAttribute('aria-pressed', 'true');
  await expect(results.getByText('Where can I review payments and settlements?')).toBeVisible();
  await expect(main(page).getByText(/contact.*unavailable|no verified support contact/i)).toBeVisible();
  await expect(main(page).locator('a[href^="mailto:"], a[href^="tel:"]')).toHaveCount(0);
});

test('creates a plain-text ticket, appends one seller reply and clears preview writes on reload', async ({ page }) => {
  const title = 'Preview packing note <strong>plain text</strong>';
  const body = 'Synthetic packing issue\nSecond line <em>plain text</em>.';
  const message = 'Synthetic seller update <b>literal markup</b>.';
  const requests: string[] = [];
  page.on('request', (request) => {
    if (['fetch', 'xhr'].includes(request.resourceType())) requests.push(request.url());
  });
  await openSupport(page);
  await openCreate(page);
  await fillRequest(page, 'Products and inventory', title, body);
  await expect(main(page).getByLabel('Order reference')).toHaveCount(0);
  await expect(main(page).getByLabel('Payment reference')).toHaveCount(0);
  await submit(page).click();
  await expect(heading(page, title)).toBeVisible();
  await expect(main(page).getByText(/Synthetic packing issue\s+Second line <em>plain text<\/em>\./)).toBeVisible();
  await expect(main(page).getByText('Open', { exact: true })).toBeVisible();
  await reply(page).fill(message);
  await addReply(page).click();
  await expect(sellerMessage(page, message)).toHaveCount(1);
  await expect(main(page).getByText('Open', { exact: true })).toBeVisible();
  await navigateInApp(page, support());
  await expect(ticket(page, title)).toHaveCount(1);
  expect(await page.evaluate(() => Object.values(localStorage).join(' ') + Object.values(sessionStorage).join(' '))).not.toContain('Synthetic packing issue');
  expect(requests).toEqual([]);
  await page.reload();
  await expect(ticket(page, PACKING)).toBeVisible();
  await expect(ticket(page, title)).toHaveCount(0);
});

test('preserves the five ticket statuses and keeps resolved and closed conversations read-only', async ({ page }) => {
  await openSupport(page);
  for (const [title, status, canReply] of [
    [PACKING, 'Open', true],
    ['Inventory adjustment history', 'Under review', true],
    [EXCEPTIONAL, 'Awaiting seller response', true],
    [FINANCE, 'Resolved', false],
    ['Catalog page display issue', 'Closed', false],
  ] as const) {
    await test.step(status, async () => {
      await followTicket(page, title);
      await expect(main(page).getByText(status, { exact: true })).toBeVisible();
      if (canReply) {
        await expect(reply(page)).toBeVisible();
      } else {
        await expect(reply(page)).toHaveCount(0);
        await expect(addReply(page)).toHaveCount(0);
      }
      await expect(main(page).getByRole('button', { name: /resolve ticket|close ticket|reopen|escalate/i })).toHaveCount(0);
      await navigateInApp(page, support());
    });
  }
});

test('validates exceptional complaint order scope and item identification before recording the issue', async ({ page }) => {
  await openSupport(page);
  await followTicket(page, EXCEPTIONAL);
  await expect(main(page).getByText(/consumer/i).first()).toBeVisible();
  await expect(main(page)).not.toContainText(/consumer@|fixture\.invalid|phone number|private note/i);
  await expect(main(page).getByRole('button', { name: /refund|replacement|collect return|reject claim/i })).toHaveCount(0);
  await navigateInApp(page, support());
  await main(page).getByLabel('Search tickets').fill('SUP-FX-00012');
  await followTicket(page, 'Item identification follow-up');
  await expect(main(page).getByText(/recorded outcome/i).first()).toBeVisible();
  await expect(main(page).getByText('Resolved', { exact: true })).toBeVisible();
  await expect(reply(page)).toHaveCount(0);
  await navigateInApp(page, support());
  await openCreate(page);
  await fillRequest(page, 'Exceptional order complaint', 'Damaged garment in a synthetic order', 'A sample garment arrived with a torn seam.');
  const order = main(page).getByLabel('Order reference');
  const item = main(page).getByLabel(/Affected item/);
  await main(page).getByLabel('Complaint reason').selectOption({ label: 'Damaged product' });
  await submit(page).click();
  await expect(order).toHaveAttribute('aria-invalid', 'true');
  await item.fill('Line 1, tie-dye scarf');
  await main(page).getByLabel('Quantity').fill('1');
  await order.fill('MY-20261112-FX99');
  await submit(page).click();
  await expect(order).toHaveAttribute('aria-invalid', 'true');
  const unknown = await describedText(order);
  expect(unknown).toContain('Enter a valid reference for this store.');
  await order.fill(FOREIGN_ORDER);
  await submit(page).click();
  await expect(order).toHaveAttribute('aria-invalid', 'true');
  expect(await describedText(order)).toBe(unknown);
  await order.fill(MULTI_ITEM_ORDER);
  await item.clear();
  await submit(page).click();
  await expect(item).toHaveAttribute('aria-invalid', 'true');
  await item.fill('Unspecified product');
  await submit(page).click();
  await expect(item).toHaveAttribute('aria-invalid', 'true');
  await item.fill('Line 1, tie-dye scarf');
  await submit(page).click();
  await expect(heading(page, 'Damaged garment in a synthetic order')).toBeVisible();
  await expect(main(page).getByText(MULTI_ITEM_ORDER, { exact: true }).first()).toBeVisible();
  await expect(main(page).getByText('Damaged product', { exact: true })).toBeVisible();
  await expect(main(page).getByText('Seller raised', { exact: true })).toBeVisible();
});

test('shows only authorized financial references and refuses finance, account and team categories for Managers', async ({ page }) => {
  await openSupport(page);
  await followTicket(page, FINANCE);
  await expect(main(page).getByText('STL-FX-INDIGO-OPEN', { exact: true })).toBeVisible();
  await expect(main(page)).not.toContainText(/Available balance|Account ending|3456|₹|Settlement breakdown/);
  const financePath = new URL(page.url()).pathname;
  await navigateInApp(page, support());
  await openCreate(page);
  await fillRequest(page, 'Payments and settlements', 'Synthetic payment reference question', 'Please explain the related test reference.');
  const reference = main(page).getByLabel('Payment reference');
  await main(page).getByLabel('Reference type').selectOption({ label: 'Settlement reference' });
  await reference.fill('STL-FX-MIRA-HOLD');
  await submit(page).click();
  await expect(reference).toHaveAttribute('aria-invalid', 'true');
  await reference.fill('STL-FX-INDIGO-OPEN');
  await submit(page).click();
  await expect(heading(page, 'Synthetic payment reference question')).toBeVisible();
  await switchStore(page, /Kora Threads/);
  await openViaStoreNav(page);
  await expect(ticket(page, 'Dispatch screen question')).toBeVisible();
  await expect(ticket(page, FINANCE)).toHaveCount(0);
  await main(page).getByText('Where can I review payments and settlements?').click();
  await expect(main(page).getByRole('link', { name: 'Open payments and settlements' })).toHaveCount(0);
  await openCreate(page);
  for (const label of ['Payments and settlements', 'Account and store', 'Team and permissions']) {
    await expect(category(page).getByRole('option', { name: label, exact: true })).toHaveCount(0);
  }
  await expect(category(page).getByRole('option', { name: 'Exceptional order complaint' })).toHaveCount(1);
  await navigateInApp(page, financePath.replace(INDIGO, KORA));
  await expect(main(page).getByText('This ticket is unavailable', { exact: true })).toBeVisible();
  await expect(main(page)).not.toContainText(/LEDGER|STL-FX-INDIGO-OPEN|Settlement reference question/);
});

test('restricted Owners request lifecycle help while Staff receive general help only', async ({ page }) => {
  await openSupport(page, SUTRA);
  await expect(main(page).getByText(/Account and store assistance only/i)).toBeVisible();
  await followTicket(page, 'Store approval follow-up');
  await reply(page).fill('Synthetic documents are ready for review.');
  await addReply(page).click();
  await expect(sellerMessage(page, 'Synthetic documents are ready for review.')).toBeVisible();
  await expect(main(page).getByText('Awaiting seller response', { exact: true })).toBeVisible();
  await navigateInApp(page, support(SUTRA));
  await openCreate(page);
  await expect(category(page).getByRole('option', { name: 'Account and store' })).toHaveCount(1);
  await expect(category(page).getByRole('option', { name: /Orders|Payments|Team|Technical|Exceptional/i })).toHaveCount(0);
  await fillRequest(page, 'Account and store', 'Synthetic approval question', 'I have a question about my sample store status.');
  const reason = main(page).getByLabel('Account reason');
  await expect(reason.getByRole('option', { name: /Ownership/i })).toHaveCount(0);
  await reason.selectOption({ label: 'Account or store lifecycle assistance' });
  await submit(page).click();
  await expect(heading(page, 'Synthetic approval question')).toBeVisible();
  await switchStore(page, /Mira Handloom/);
  await openViaStoreNav(page);
  await expect(ticket(page, 'Store suspension guidance')).toBeVisible();
  await expect(ticket(page, 'Synthetic approval question')).toHaveCount(0);
  await navigateInApp(page, `/s/${MIRA}/payments`);
  await expect(page.getByTestId('payments-suspended-alert')).toBeVisible();
  await navigateInApp(page, support());
  const privatePath = await followTicket(page, PRIVATE);
  await signOut(page);
  await openFixturePreview(page);
  await page.getByRole('button', { name: STAFF }).click();
  await navigateInApp(page, support());
  await expect(heading(page, 'Help & support')).toBeVisible();
  await expect(main(page).getByText(/Your role can use the Help Center/i)).toBeVisible();
  await expect(newRequest(page)).toHaveCount(0);
  await expect(main(page).getByLabel('Search tickets')).toHaveCount(0);
  await expect(ticket(page, PRIVATE)).toHaveCount(0);
  await navigateInApp(page, privatePath);
  await expect(main(page).getByText('This ticket is unavailable', { exact: true })).toBeVisible();
  await expect(reply(page)).toHaveCount(0);
  await navigateInApp(page, `${support()}/new`);
  await expect(subject(page)).toHaveCount(0);
  await expect(main(page).getByText(/not available|unavailable|cannot create/i).first()).toBeVisible();
  await navigateInApp(page, support(KORA));
  await expect(page.getByText('This store is not available to your account')).toBeVisible();
});

test('preserves create and reply drafts after recoverable failures and blocks repeated submits', async ({ page }) => {
  await openSupport(page);
  await openCreate(page);
  const title = 'Synthetic retry preserves the draft';
  const body = 'Fictional details remain after a recoverable error.';
  const message = 'One synthetic reply after reconnecting.';
  await fillRequest(page, 'Technical assistance', title, body);
  await scenario(page).selectOption('error');
  await submit(page).click();
  await expect(main(page).getByRole('alert').first()).toBeVisible();
  await expect(subject(page)).toHaveValue(title);
  await expect(description(page)).toHaveValue(body);
  await scenario(page).selectOption('slow');
  await submit(page).dblclick();
  await expect(submit(page)).toBeDisabled();
  await expect(heading(page, title)).toBeVisible({ timeout: 12_000 });
  await reply(page).fill(message);
  await setNextDataScenario(page, 'error');
  await addReply(page).click();
  await expect(main(page).getByRole('alert').first()).toBeVisible();
  await expect(reply(page)).toHaveValue(message);
  await setNextDataScenario(page, 'slow');
  await addReply(page).dblclick();
  await expect(addReply(page)).toBeDisabled();
  await expect(sellerMessage(page, message)).toHaveCount(1, { timeout: 12_000 });
  await scenario(page).selectOption('ready');
  await navigateInApp(page, support());
  await expect(ticket(page, title)).toHaveCount(1);
  await followTicket(page, title);
  await expect(sellerMessage(page, message)).toHaveCount(1);

  const unsent = 'Keep this synthetic reply while the ticket reconnects.';
  await reply(page).fill(unsent);
  await scenario(page).selectOption('error');
  await expect(main(page).getByRole('alert').getByText(/ticket could not load/i)).toBeVisible();
  await expect(reply(page)).toHaveCount(0);
  await expect(heading(page, title)).toHaveCount(0);
  await scenario(page).selectOption('ready');
  await expect(heading(page, title)).toBeVisible();
  await expect(reply(page)).toHaveValue(unsent);
  await expect(sellerMessage(page, unsent)).toHaveCount(0);
});

test('removes Help & Support access after an active membership is revoked', async ({ page }) => {
  await openSupport(page, INDIGO, STAFF);
  await expect(main(page).getByLabel('Search help')).toBeVisible();
  await signOut(page);
  await openFixturePreview(page);
  await page.getByRole('button', { name: OWNER }).click();
  await expect(page).toHaveURL(/\/select-store$/);
  await navigateInApp(page, `/s/${INDIGO}/team`);
  await page.getByRole('button', { name: 'Revoke access for Fixture Staff' }).click();
  await page.getByTestId('confirm-revoke-member-btn').click();
  await expect(page.getByTestId('team-feedback-banner')).toContainText('Revoked store access for Fixture Staff.');
  await signOut(page);
  await openFixturePreview(page);
  await page.getByRole('button', { name: STAFF }).click();
  await expect(page).not.toHaveURL(/\/sign-in$/);
  await navigateInApp(page, support());
  await expect(page.getByText('This store is not available to your account')).toBeVisible();
  await expect(main(page).getByLabel('Search help')).toHaveCount(0);
});

test('discards drafts and stale reads and rejects delayed writes after an account generation change', async ({ page }) => {
  await openSupport(page);
  const pending = 'Synthetic write from an earlier session';
  const privatePath = await followTicket(page, PRIVATE);
  await navigateInApp(page, support());
  await openCreate(page);
  await fillRequest(page, 'Technical assistance', 'Indigo local draft', 'Keep this in the Indigo form only.');
  await switchStore(page, /Kora Threads/);
  await openViaStoreNav(page);
  await openCreate(page);
  await expect(subject(page)).toHaveValue('');
  await expect(description(page)).toHaveValue('');
  await scenario(page).selectOption('slow');
  await navigateInApp(page, privatePath);
  await expect(main(page).getByText('Loading ticket details', { exact: true })).toBeVisible();
  await expect(heading(page, PRIVATE)).toHaveCount(0);
  await switchStore(page, /Kora Threads/);
  await openViaStoreNav(page);
  await expect(ticket(page, 'Dispatch screen question')).toBeVisible({ timeout: 12_000 });
  await expect(main(page)).not.toContainText(PRIVATE);

  await navigateInApp(page, support());
  await openCreate(page);
  await fillRequest(page, 'Technical assistance', pending, 'This delayed write belongs to the earlier session.');
  await submit(page).click();
  await expect(submit(page)).toBeDisabled();
  await signOut(page);
  await openFixturePreview(page);
  await page.getByRole('button', { name: OWNER }).click();
  await expect(page).toHaveURL(/\/select-store$/);
  await navigateInApp(page, support());
  await expect(ticket(page, PACKING)).toBeVisible({ timeout: 12_000 });
  await expect(ticket(page, pending)).toHaveCount(0);
  await expect(page).toHaveURL(new RegExp(`${support()}$`));
  await openCreate(page);
  await expect(subject(page)).toHaveValue('');
  await signOut(page);
  await openFixturePreview(page);
  await page.getByRole('button', { name: STAFF }).click();
  await navigateInApp(page, privatePath);
  await expect(main(page).getByText('This ticket is unavailable', { exact: true })).toBeVisible();
  await expect(main(page)).not.toContainText(PRIVATE);
});

test('loads, empties and recovers the ticket list through the fixture scenarios', async ({ page }) => {
  await openSupport(page);
  await expect(ticket(page, PACKING)).toBeVisible();
  await scenario(page).selectOption('empty');
  await expect(main(page).getByText(/no (support )?tickets/i).first()).toBeVisible();
  await expect(ticket(page, PACKING)).toHaveCount(0);
  await scenario(page).selectOption('error');
  const retry = main(page).getByRole('button', { name: /try again|retry/i });
  await expect(retry).toBeVisible();
  await setNextDataScenario(page, 'ready');
  await retry.click();
  await expect(ticket(page, PACKING)).toBeVisible();
  await openCreate(page);
  await scenario(page).selectOption('slow');
  await navigateInApp(page, support());
  await expect(main(page).getByText(/Loading( support)? tickets/i).first()).toBeVisible();
  await expect(ticket(page, PACKING)).toBeVisible({ timeout: 12_000 });
  const filter = main(page).getByLabel('Search tickets');
  await filter.fill('FX-00001');
  await expect(ticket(page, PACKING)).toBeVisible();
  await expect(ticket(page, EXCEPTIONAL)).toHaveCount(0);
  await filter.fill('zz-no-ticket');
  await expect(ticket(page, PACKING)).toHaveCount(0);
  await expect(main(page).getByText(/no (matching )?(support )?tickets/i).first()).toBeVisible();
  await main(page).getByRole('button', { name: 'Clear filters' }).click();
  await main(page).getByLabel('Status', { exact: true }).selectOption({ label: 'Awaiting seller response' });
  await expect(ticket(page, EXCEPTIONAL)).toBeVisible();
  await expect(ticket(page, PACKING)).toHaveCount(0);
  await expect(page).toHaveURL(new RegExp(`${support()}$`));
});

test('has no axe violations on Help Center search and an empty result', async ({ page }) => {
  await openSupport(page);
  await expect(ticket(page, PACKING)).toBeVisible();
  await expectNoAxeViolations(page);
  await main(page).getByLabel('Search help').fill('zz-no-help-topic');
  await expectNoAxeViolations(page);
});

test('exposes keyboard focus, an announced error summary and labelled field errors', async ({ page }) => {
  await openSupport(page);
  await openCreate(page);
  await category(page).selectOption({ label: 'Orders and fulfilment' });
  await submit(page).focus();
  await expect(submit(page)).toBeFocused();
  await submit(page).press('Enter');
  const summary = main(page).getByRole('alert').first();
  await expect(summary).toBeVisible();
  await expect(summary).toBeFocused();
  for (const field of [subject(page), description(page)]) {
    await expect(field).toHaveAttribute('aria-invalid', 'true');
    expect(await describedText(field), 'invalid field should reference explanatory text').toMatch(/Enter a (subject|description)\./);
  }
  await expectNoAxeViolations(page);
});

test('has no axe violations on the conversation and restricted assistance', async ({ page }) => {
  await openSupport(page);
  await followTicket(page, EXCEPTIONAL);
  await expectNoAxeViolations(page);
  await navigateInApp(page, support(SUTRA));
  await expect(ticket(page, 'Store approval follow-up')).toBeVisible();
  await expectNoAxeViolations(page);
});

test('lays out help, complaint intake and conversation within the requested viewport matrix', async ({ page }, testInfo) => {
  test.setTimeout(90_000);
  await openSupport(page);
  const configured = page.viewportSize();
  if (configured === null) throw new Error('Expected a configured viewport');
  const sizes = testInfo.project.name === 'desktop-1280'
    ? RESPONSIVE_SIZES
    : [[configured.width, configured.height]] as const;
  for (const [width, height] of sizes) {
    await test.step(`${width} × ${height}`, async () => {
      await page.setViewportSize({ width, height });
      await navigateInApp(page, support());
      const longStatus = main(page).locator('[data-status="awaiting_seller"]').filter({ hasText: 'Awaiting seller response' });
      await expect(longStatus).toBeVisible();
      await expectFits(page, longStatus);
      await expectNoHorizontalOverflow(page);
      await expectMobileClearance(page, main(page).getByRole('region', { name: 'Contact MYOON support' }));
      await openCreate(page);
      await category(page).selectOption({ label: 'Exceptional order complaint' });
      await expectNoHorizontalOverflow(page);
      await expectFits(page, main(page).getByLabel('Order reference'));
      await expectMobileClearance(page, submit(page));
      await navigateInApp(page, support());
      await followTicket(page, EXCEPTIONAL);
      const reference = main(page).getByText('SUP-FX-00003', { exact: true }).first();
      await expect(reference).toBeVisible();
      await expectFits(page, reference);
      await expectNoHorizontalOverflow(page);
      await expectMobileClearance(page, addReply(page));
    });
  }

  await navigateInApp(page, support());
  await openCreate(page);
  const longTitle = `Synthetic-${'W'.repeat(100)}`;
  await fillRequest(page, 'Technical assistance', longTitle, 'A synthetic subject with a long unbroken segment.');
  await submit(page).click();
  const longHeading = heading(page, longTitle);
  const generatedReference = main(page).getByText(/^SUP-FX-[0-9A-F]{12}$/, { exact: true });
  await expect(longHeading).toBeVisible();
  await expect(generatedReference).toBeVisible();
  for (const [width, height] of sizes) {
    await page.setViewportSize({ width, height });
    await expectFits(page, generatedReference);
    const clipsText = await longHeading.evaluate((element) => element.scrollWidth > element.clientWidth + 1);
    expect(clipsText, `long ticket subject should fit at ${width}px`).toBe(false);
    await expectNoHorizontalOverflow(page);
  }
});
