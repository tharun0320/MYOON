import fs from 'node:fs';
import path from 'node:path';
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { enterAs } from './helpers';

// S1B-4B-1 review screenshots, written to MYOON/docs/screenshots/s1b4b1.
const OUT_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 's1b4b1');
const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const MIRA = 'devfx-mira-handloom';

function shooter(page: Page, testInfo: TestInfo) {
  return async (name: string) => {
    fs.mkdirSync(OUT_DIR, { recursive: true });
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
  };
}

test.describe('S1B-4B-1 review screenshots', () => {
  test('owner team overview, invite modal, token preview, role modal and audit log', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Owner of several stores/);
    await page.goto(`/s/${INDIGO}/team`);
    await expect(page.getByTestId('team-members-panel')).toBeVisible();
    await shot('01-team-owner');

    await page.getByTestId('invite-member-btn').click();
    const modal = page.getByTestId('invite-member-modal');
    await expect(modal).toBeVisible();
    await shot('02-team-invite-modal');

    await modal.getByLabel(/Teammate email/i).fill('newcomer@fixture.invalid');
    await modal.getByLabel(/Permitted role/i).selectOption('manager');
    await modal.getByTestId('submit-invite-btn').click();
    await expect(page.getByTestId('invite-preview-banner')).toBeVisible();
    await shot('03-team-invite-preview');

    await page.getByRole('button', { name: 'Change role for Asha Nair' }).click();
    await expect(page.getByTestId('role-change-modal')).toBeVisible();
    await shot('04-team-role-modal');
    await page.keyboard.press('Escape');
  });

  test('manager read-only, suspended store and staff denied views', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Owner of several stores/);

    await page.goto(`/s/${KORA}/team`);
    await expect(page.getByTestId('team-manager-readonly-alert')).toBeVisible();
    await shot('05-team-manager-readonly');

    await page.goto(`/s/${MIRA}/team`);
    await expect(page.getByTestId('team-suspended-alert')).toBeVisible();
    await shot('06-team-suspended');

    await page.evaluate(() => {
      window.sessionStorage.clear();
    });
    await enterAs(page, /Counter staff/);
    await page.goto(`/s/${INDIGO}/team`);
    await expect(page.getByText('Your role cannot open team management')).toBeVisible();
    await shot('07-team-staff-denied');
  });
});
