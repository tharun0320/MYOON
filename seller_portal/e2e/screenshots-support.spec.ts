import fs from 'node:fs';
import path from 'node:path';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, openFixturePreview, storeNav } from './helpers';

const OUT = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 'help-support');
const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const SUTRA = 'devfx-sutra-lane';
const MIRA = 'devfx-mira-handloom';
const OWNER = /Owner of several stores/;
const SUPPORT = (store = INDIGO) => `/s/${store}/support`;
const SIZES = [
  [1920, 1080], [1440, 900], [1366, 768], [1280, 800], [1200, 800],
  [1100, 800], [1024, 768], [768, 1024], [390, 844], [360, 800],
] as const;

const main = (page: Page) => page.getByRole('main');
const heading = (page: Page, name: string) => main(page).getByRole('heading', { level: 1, name, exact: true });
const ticket = (page: Page, name: string) => main(page).getByRole('link').filter({ hasText: name });
const field = (page: Page, name: string | RegExp) => main(page).getByLabel(name);

async function save(page: Page, filename: string, fullPage = false) {
  fs.mkdirSync(OUT, { recursive: true });
  await page.evaluate(() => document.fonts.ready);
  if (fullPage) await scrollToTop(page);
  await page.screenshot({ path: path.join(OUT, filename), fullPage, animations: 'disabled', scale: 'device' });
}

async function scrollToTop(page: Page) {
  await page.evaluate(() => {
    window.scrollTo({ top: 0, left: 0, behavior: 'instant' });
  });
  await expect.poll(() => page.evaluate(() => window.scrollY)).toBe(0);
}

async function openHome(page: Page, store = INDIGO) {
  await page.goto(SUPPORT(store));
  await expect(heading(page, 'Help & support')).toBeVisible();
}

async function openTicket(page: Page, name: string) {
  await ticket(page, name).click();
  await expect(heading(page, name)).toBeVisible();
  await scrollToTop(page);
}

async function openCreate(page: Page) {
  await main(page).getByRole('link', { name: 'Create a support request' }).first().click();
  await expect(heading(page, 'Create a support request')).toBeVisible();
}

// Explicit gallery runs leave regular and full regression runs free to preserve approved captures.
if (process.env.CAPTURE_HELP_SUPPORT === '1') {
  test.describe('Phase 11 support visual verification gallery', () => {
    test.use({ deviceScaleFactor: 2 });

    test('captures the real fixture screens', async ({ page }, testInfo) => {
      test.setTimeout(90_000);
      await page.clock.setFixedTime(new Date('2026-11-25T06:30:00Z'));
      await enterAs(page, OWNER);
      await openHome(page);
      await expect(ticket(page, 'Packing status question')).toBeVisible();

      if (testInfo.project.name === 'desktop-1280') {
        for (const [width, height] of SIZES) {
          await page.setViewportSize({ width, height });
          await save(page, `viewport-${width}x${height}-help-center.png`);
        }
        await page.setViewportSize({ width: 1440, height: 900 });
        await save(page, 'desktop-1440-help-center-and-tickets.png', true);
        await field(page, 'Search help').fill('order reference');
        const faq = main(page).locator('summary').filter({ hasText: 'Where can I find an order reference?' });
        await expect(faq).toBeVisible();
        await faq.click();
        await expect(faq.locator('..')).toHaveAttribute('open', '');
        await save(page, 'desktop-1440-help-search-expanded-faq.png');
        await field(page, 'Search help').fill('zz-no-help-topic');
        await expect(main(page).getByText('No matching help topics')).toBeVisible();
        await save(page, 'desktop-1440-help-search-no-match.png');
        await field(page, 'Search help').clear();

        await openCreate(page);
        await field(page, /^Category$/).selectOption({ label: 'Orders and fulfilment' });
        await field(page, 'Order reference').fill('MY-20261112-FX06');
        await field(page, /^Subject$/).fill('Packing note for a sample order');
        await field(page, /^Description$/).fill('The packing screen shows an earlier step for this synthetic order. Please confirm where to check it.');
        await save(page, 'desktop-1440-create-order-request.png', true);
        await main(page).getByRole('button', { name: 'Submit request' }).click();
        await expect(heading(page, 'Packing note for a sample order')).toBeVisible();
        await field(page, 'Your reply').fill('The sample packing screen now shows the correct step.');
        await main(page).getByRole('button', { name: 'Add reply' }).click();
        await expect(main(page).getByRole('region', { name: 'Conversation' }).locator('li[data-actor="seller"]')
          .getByText('The sample packing screen now shows the correct step.')).toBeVisible();
        await save(page, 'desktop-1440-created-ticket-with-reply.png', true);
        await openHome(page);

        await openTicket(page, 'Settlement reference question');
        await expect(main(page).getByText('STL-FX-INDIGO-OPEN', { exact: true })).toBeVisible();
        await save(page, 'desktop-1440-owner-financial-ticket.png', true);
        await page.goto(new URL(page.url()).pathname.replace(INDIGO, KORA));
        await expect(main(page).getByText('This ticket is unavailable', { exact: true })).toBeVisible();
        await save(page, 'desktop-1440-manager-financial-ticket-denial.png');
        await openHome(page, MIRA);
        await openTicket(page, 'Store suspension guidance');
        await save(page, 'desktop-1440-suspended-store-conversation.png', true);
      }

      if (testInfo.project.name === 'tablet-768') {
        await openCreate(page);
        await field(page, /^Category$/).selectOption({ label: 'Exceptional order complaint' });
        await field(page, 'Order reference').fill('MY-20261112-FX10');
        await field(page, 'Complaint reason').selectOption({ label: 'Damaged product' });
        await field(page, /Affected item/).fill('Line 1, tie-dye scarf');
        await field(page, 'Quantity').fill('1');
        await field(page, /^Subject$/).fill('Torn edge on a sample scarf');
        await field(page, /^Description$/).fill('A torn edge was reported on the identified scarf. This description uses synthetic details.');
        await save(page, 'tablet-768-exceptional-complaint-intake.png', true);
        await openHome(page);
        await openTicket(page, 'Damaged item in a delivered order');
        await save(page, 'tablet-768-consumer-origin-complaint.png', true);
        await openHome(page);
        await field(page, 'Search tickets').fill('SUP-FX-00012');
        await openTicket(page, 'Item identification follow-up');
        await expect(main(page).getByText(/recorded outcome/i).first()).toBeVisible();
        await save(page, 'tablet-768-exceptional-complaint-outcome.png', true);
        await openHome(page, SUTRA);
        await expect(main(page).getByText(/Account and store assistance only/)).toBeVisible();
        await save(page, 'tablet-768-pending-store-help.png', true);
        await openCreate(page);
        await expect(field(page, /^Category$/).getByRole('option', { name: 'Account and store' })).toHaveCount(1);
        await save(page, 'tablet-768-pending-store-account-request.png', true);
      }

      if (testInfo.project.name === 'mobile-360') {
        await page.setViewportSize({ width: 360, height: 800 });
        await storeNav(page).getByRole('button', { name: 'More' }).click();
        await expect(page.getByRole('dialog', { name: 'More sections' }).getByRole('link', { name: 'Help & Support' })).toBeVisible();
        await save(page, 'mobile-360-more-menu.png');
        await page.getByRole('dialog', { name: 'More sections' }).getByRole('link', { name: 'Help & Support' }).click();
        await openCreate(page);
        await field(page, /^Category$/).selectOption({ label: 'Exceptional order complaint' });
        await main(page).getByRole('button', { name: 'Submit request' }).click();
        await expect(main(page).getByRole('alert').first()).toBeFocused();
        await save(page, 'mobile-360-accessible-form-errors.png');
        await openHome(page);
        const complaint = 'Damaged item in a delivered order';
        await openTicket(page, complaint);
        await save(page, 'mobile-360-complaint-detail.png');
        await field(page, 'Your reply').scrollIntoViewIfNeeded();
        await page.evaluate(() => {
          window.scrollTo(0, document.documentElement.scrollHeight);
        });
        await save(page, 'mobile-360-conversation-reply-clearance.png');
        await page.getByRole('button', { name: 'Sign out', exact: true }).click();
        await expect(page).toHaveURL(/\/sign-in$/);
        await openFixturePreview(page);
        await page.getByRole('button', { name: /Counter staff/ }).click();
        await expect(page).toHaveURL(new RegExp(`/s/${INDIGO}$`));
        await openHome(page);
        await expect(main(page).getByText(/Your role can use the Help Center/)).toBeVisible();
        await page.evaluate(() => {
          window.scrollTo(0, document.documentElement.scrollHeight);
        });
        await save(page, 'mobile-360-staff-general-help.png');
      }
    });
  });
}
