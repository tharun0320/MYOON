import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { chromium } from '@playwright/test';
import { apiUrl, mailLink, publicKey, totp, workdir } from './admin-auth-support.mjs';

const root = join(workdir, '..', '..');
const origin = 'http://localhost:5175';
const target = join(root, 'docs', 'backend-learning', 'img', '04b1');
const sleep = (seconds) => new Promise((resolve) => setTimeout(resolve, seconds * 1000));

async function withAdminBrowser(run) {
  mkdirSync(target, { recursive: true });
  const server = spawn(process.execPath,
    [join(root, 'node_modules', 'vite', 'bin', 'vite.js'), '--mode', 'local-supabase'],
    {
      cwd: join(root, 'admin_panel'),
      env: { ...process.env, VITE_MYOON_ADMIN_SUPABASE_URL: apiUrl, VITE_MYOON_ADMIN_SUPABASE_PUBLISHABLE_KEY: publicKey },
      windowsHide: true,
      stdio: 'ignore',
    });
  let browser;
  try {
    for (let attempt = 0; attempt < 60; attempt += 1) {
      assert.equal(server.exitCode, null, 'The dedicated admin Vite server remains running');
      if (await fetch(origin).then((r) => r.ok).catch(() => false)) break;
      if (attempt === 59) throw new Error('The loopback Admin Panel did not become available');
      await sleep(0.5);
    }
    browser = await chromium.launch({ channel: 'msedge', args: ['--disable-background-networking'] });
    const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
    const page = await context.newPage();
    page.setDefaultTimeout(12_000);
    return await run(page);
  } finally {
    if (browser) await browser.close();
    server.kill();
  }
}
const heading = (page, name) => page.getByRole('heading', { name, exact: true });
const click = (page, name) => page.getByRole('button', { name, exact: true }).click();
async function snapshot(page, file, masks = []) {
  const scan = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  assert.deepEqual(scan.violations.map((violation) => violation.id), [], 'Accessibility issues in ' + file);
  await page.screenshot({ path: join(target, file), fullPage: true, mask: masks, maskColor: '#f1eff9' });
}
async function openSignIn(page, record) {
  await heading(page, 'Employee sign in').waitFor();
  await page.getByLabel('Work email').fill(record.email);
  await page.getByLabel('Password', { exact: true }).fill(record.password);
  await click(page, 'Continue');
}

export async function captureMailPage(record, kind) {
  const invite = kind === 'invite';
  const url = await mailLink(record.email, invite ? '/accept-invite' : '/recover-account');
  return withAdminBrowser(async (page) => {
    await page.goto(url.href);
    await heading(page, invite ? 'Accept your invitation' : 'Recover your account').waitFor();
    assert.equal(new URL(page.url()).searchParams.has('token_hash'), false, 'The employee email token is removed from the address bar');
    await snapshot(page, invite ? '02-accept-invitation.png' : '08-account-recovery.png');
  });
}
export async function captureAdminScreens(record) {
  return withAdminBrowser(async (page) => {
    await page.goto(origin);
    await heading(page, 'Employee sign in').waitFor();
    await snapshot(page, '01-sign-in.png');
    await openSignIn(page, record);
    await heading(page, 'Verify your sign-in').waitFor();
    await snapshot(page, '04-mfa-verification.png');
    await page.locator('input[name="code"]').fill(totp(record.factor.secret));
    await click(page, 'Verify and sign in');
    await heading(page, 'Admin overview').waitFor();
    await snapshot(page, '05-dashboard.png');
    await page.getByRole('link', { name: 'Employees', exact: true }).click();
    await heading(page, 'Employees').waitFor();
    await page.getByText(record.email, { exact: true }).first().waitFor();
    await snapshot(page, '06-employees.png');
    await page.getByRole('link', { name: 'Audit log', exact: true }).click();
    await heading(page, 'Audit log').waitFor();
    await snapshot(page, '07-audit-history.png');
    assert.equal(await page.evaluate(() => localStorage.length + sessionStorage.length), 0, 'Admin Auth and requests stay out of web storage');
    await click(page, 'Sign out');
    await heading(page, 'Employee sign in').waitFor();
  });
}
export async function captureSetup(record) {
  return withAdminBrowser(async (page) => {
    await page.goto(origin);
    await openSignIn(page, record);
    await heading(page, 'Set up your authenticator').waitFor();
    await snapshot(page, '03-mfa-setup.png', [page.locator('.totp-qr'), page.locator('.totp-secret')]);
    await click(page, 'Back to sign in');
    await heading(page, 'Employee sign in').waitFor();
  });
}

