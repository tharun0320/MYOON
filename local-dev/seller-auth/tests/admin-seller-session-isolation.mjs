import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { join } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { chromium } from '@playwright/test';
import { apiUrl, publicKey, totp, workdir } from './admin-auth-support.mjs';

const root = join(workdir, '..', '..');
const sellerOrigin = 'http://localhost:5174';
const adminOrigin = 'http://localhost:5175';
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function waitForUrl(url, server, label) {
  for (let attempt = 0; attempt < 60; attempt += 1) {
    assert.equal(server.exitCode, null, label + ' dev server exited unexpectedly');
    if (await fetch(url).then((r) => r.ok).catch(() => false)) return;
    await sleep(500);
  }
  throw new Error(label + ' dev server did not become ready at ' + url);
}

export async function verifySeparateBrowserSessions(adminRecord) {
  const sellerServer = spawn(
    process.execPath,
    [join(root, 'node_modules', 'vite', 'bin', 'vite.js'), '--mode', 'local-supabase'],
    { cwd: join(root, 'seller_portal'), windowsHide: true, stdio: 'ignore' },
  );
  const adminServer = spawn(
    process.execPath,
    [join(root, 'node_modules', 'vite', 'bin', 'vite.js'), '--mode', 'local-supabase'],
    {
      cwd: join(root, 'admin_panel'),
      env: { ...process.env, VITE_MYOON_ADMIN_SUPABASE_URL: apiUrl, VITE_MYOON_ADMIN_SUPABASE_PUBLISHABLE_KEY: publicKey },
      windowsHide: true,
      stdio: 'ignore',
    },
  );
  let browser;
  try {
    await Promise.all([
      waitForUrl(sellerOrigin + '/sign-in', sellerServer, 'Seller Portal'),
      waitForUrl(adminOrigin, adminServer, 'Admin Panel'),
    ]);

    browser = await chromium.launch({ channel: 'msedge', args: ['--disable-background-networking'] });
    const context = await browser.newContext({ viewport: { width: 1440, height: 960 } });

    // Tab 1: sign in as synthetic Seller Manager (+919000000103 / 500103 to avoid 101/102 cooldowns)
    const sellerPage = await context.newPage();
    sellerPage.setDefaultTimeout(15_000);
    await sellerPage.goto(sellerOrigin + '/sign-in');
    await sellerPage.getByLabel('Mobile number').fill('9000000103');
    await sellerPage.getByRole('button', { name: 'Send code' }).click();
    await sellerPage.getByLabel('6-digit code').waitFor();
    await sellerPage.getByLabel('6-digit code').fill('500103');
    await sellerPage.getByRole('button', { name: 'Verify and sign in' }).click();
    await sellerPage.waitForURL(/\/s\/local-test-store-a/);
    assert.ok(await sellerPage.evaluate(() => localStorage.getItem('myoon-seller-local-auth')), 'Seller session stored on 5174');

    // Tab 2: open Admin Panel on 5175 in the SAME browser context -> must be unauthenticated with zero web storage
    const adminPage = await context.newPage();
    adminPage.setDefaultTimeout(15_000);
    await adminPage.goto(adminOrigin);
    await adminPage.getByRole('heading', { name: 'Employee sign in', exact: true }).waitFor();
    assert.equal(await adminPage.evaluate(() => localStorage.length + sessionStorage.length), 0);
    assert.equal(await adminPage.evaluate(() => document.cookie), '');

    // Sign in as Super Admin on Tab 2 (password + TOTP)
    await adminPage.getByLabel('Work email').fill(adminRecord.email);
    await adminPage.getByLabel('Password', { exact: true }).fill(adminRecord.password);
    await adminPage.getByRole('button', { name: 'Continue', exact: true }).click();
    await adminPage.getByRole('heading', { name: 'Verify your sign-in', exact: true }).waitFor();
    await adminPage.locator('input[name="code"]').fill(totp(adminRecord.factor.secret));
    await adminPage.getByRole('button', { name: 'Verify and sign in', exact: true }).click();
    await adminPage.getByRole('heading', { name: 'Admin overview', exact: true }).waitFor();

    // Refresh Audit log screenshot with updated labels and verify WCAG 2.1 A/AA
    await adminPage.getByRole('link', { name: 'Audit log', exact: true }).click();
    await adminPage.getByRole('heading', { name: 'Audit log', exact: true }).waitFor();
    await adminPage.getByText('Sole Super Admin recovery started').first().waitFor();
    const scan = await new AxeBuilder({ page: adminPage }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
    assert.deepEqual(scan.violations.map((v) => v.id), [], 'Accessibility violations on refreshed Audit log');
    await adminPage.screenshot({
      path: join(root, 'docs', 'backend-learning', 'img', '04b1', '07-audit-history.png'),
      fullPage: true,
    });

    // Admin origin must still keep zero browser storage/cookies
    assert.equal(await adminPage.evaluate(() => localStorage.length + sessionStorage.length), 0);
    assert.equal(await adminPage.evaluate(() => document.cookie), '');

    // Sign out Admin on Tab 2 -> Seller Tab 1 must remain signed in on reload
    await adminPage.getByRole('button', { name: 'Sign out', exact: true }).click();
    await adminPage.getByRole('heading', { name: 'Employee sign in', exact: true }).waitFor();

    await sellerPage.bringToFront();
    await sellerPage.reload();
    await sellerPage.waitForURL(/\/s\/local-test-store-a/);
    assert.ok(await sellerPage.evaluate(() => localStorage.getItem('myoon-seller-local-auth')), 'Seller session survives admin sign-out');

    // Cleanly sign out Seller Tab 1
    await sellerPage.getByRole('button', { name: 'Sign out' }).first().click();
    await sellerPage.waitForURL(/\/sign-in/);
    assert.equal(await sellerPage.evaluate(() => localStorage.getItem('myoon-seller-local-auth')), null);
  } finally {
    if (browser) await browser.close();
    sellerServer.kill();
    adminServer.kill();
  }
}
