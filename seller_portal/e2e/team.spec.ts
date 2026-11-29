import { expect, test } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFixturePreview, storeNav, expectOverview } from './helpers';

const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const SUTRA = 'devfx-sutra-lane';

test.describe('team management (Stage S1B-4B-1, fixture mode)', () => {
  test('owner views team without partial tokens, preserves filter on revoke, invites, changes role and revokes access', async ({
    page,
  }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`/s/${INDIGO}/team`);

    await expect(page.getByRole('heading', { level: 1, name: 'Team management' })).toBeVisible();
    await expect(page.getByTestId('team-members-panel')).toBeVisible();
    await expect(page.getByTestId('team-invitations-panel')).toBeVisible();
    await expect(page.getByTestId('team-roles-panel')).toBeVisible();
    await expect(page.getByTestId('team-audit-panel')).toBeVisible();

    // All 4 invitation states visible & no partial bearer token suffix rendered (M4)
    const invPanel = page.getByTestId('team-invitations-panel');
    await expect(invPanel.getByText('meera.stylist@fixture.invalid')).toBeVisible();
    await expect(invPanel.getByText('asha.manager@fixture.invalid')).toBeVisible();
    await expect(invPanel.getByText('former.candidate@fixture.invalid')).toBeVisible();
    await expect(invPanel.getByText('cancelled.invite@fixture.invalid')).toBeVisible();
    await expect(invPanel).not.toContainText('****');
    await expect(invPanel).toContainText('Invitation sent');

    await invPanel.getByRole('button', { name: /^Expired/ }).click();
    await expect(invPanel.getByText('former.candidate@fixture.invalid')).toBeVisible();
    await expect(invPanel.getByText('meera.stylist@fixture.invalid')).toHaveCount(0);
    await invPanel.getByRole('button', { name: /^All/ }).click();

    // Invite newcomer@fixture.invalid as Manager
    await page.getByTestId('invite-member-btn').click();
    const inviteModal = page.getByTestId('invite-member-modal');
    await expect(inviteModal).toBeVisible();
    await inviteModal.getByLabel(/Teammate email/i).fill('newcomer@fixture.invalid');
    await inviteModal.getByLabel(/Permitted role/i).selectOption('manager');
    await inviteModal.getByTestId('submit-invite-btn').click();

    await expect(page.getByTestId('invite-member-modal')).toHaveCount(0);
    await expect(page.getByTestId('invite-preview-banner')).toBeVisible();
    await expect(page.getByTestId('invite-onetime-token')).toContainText('myoon_inv_');

    // Filter to Pending and revoke pending invite -> filter stays on Pending (L2)
    await invPanel.getByRole('button', { name: /^Pending/ }).click();
    await page.getByRole('button', { name: 'Revoke invite for newcomer@fixture.invalid' }).click();
    await expect(page.getByTestId('team-feedback-banner')).toContainText(
      'Revoked pending invitation for newcomer@fixture.invalid.',
    );
    await expect(invPanel.getByRole('button', { name: /^Pending/ })).toHaveAttribute('aria-pressed', 'true');
    await invPanel.getByRole('button', { name: /^All/ }).click();

    // Change Karthik Menon role Staff -> Manager
    await page.getByRole('button', { name: 'Change role for Karthik Menon' }).click();
    const roleModal = page.getByTestId('role-change-modal');
    await roleModal.getByLabel(/New role/i).selectOption('manager');
    await roleModal.getByTestId('confirm-role-btn').click();
    await expect(page.getByTestId('team-feedback-banner')).toContainText("Updated Karthik Menon's role to Manager.");

    // Revoke access for Karthik Menon
    await page.getByRole('button', { name: 'Revoke access for Karthik Menon' }).click();
    const revokeModal = page.getByTestId('revoke-member-modal');
    await revokeModal.getByTestId('confirm-revoke-member-btn').click();
    await expect(page.getByTestId('team-feedback-banner')).toContainText('Revoked store access for Karthik Menon.');
    await expect(page.getByTestId('team-members-panel').getByText('Karthik Menon')).toHaveCount(0);

    await expectNoHorizontalOverflow(page);
  });

  test('isolates cross-store state when switching stores and enforces manager/suspended/staff/foreign rules (M2)', async ({
    page,
  }) => {
    // Owner-multi on Store A (Indigo) creates a one-time invite preview, then switches via UI to Store B (Kora, manager) & Store C (Mira, suspended)
    await enterAs(page, /Owner of several stores/);
    await expect(page).toHaveURL(/\/select-store$/);
    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await expect(storeNav(page)).toBeVisible();
    const more1 = storeNav(page).getByRole('button', { name: 'More' });
    if (await more1.isVisible()) await more1.click();
    await page.getByRole('link', { name: 'Team', exact: true }).first().click();

    await page.getByTestId('invite-member-btn').click();
    const inviteModal = page.getByTestId('invite-member-modal');
    await inviteModal.getByLabel(/Teammate email/i).fill('isolated.preview@fixture.invalid');
    await inviteModal.getByTestId('submit-invite-btn').click();
    await expect(page.getByTestId('invite-preview-banner')).toBeVisible();
    await expect(page.getByTestId('team-feedback-banner')).toBeVisible();

    // Switch via StoreSwitcher (in-SPA) to Kora Threads where caller is read-only manager -> navigate to Team
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await expect(storeNav(page)).toBeVisible();
    const more2 = storeNav(page).getByRole('button', { name: 'More' });
    if (await more2.isVisible()) await more2.click();
    await page.getByRole('link', { name: 'Team', exact: true }).first().click();

    await expect(page.getByTestId('team-manager-readonly-alert')).toBeVisible();
    await expect(page.getByTestId('invite-preview-banner')).toHaveCount(0);
    await expect(page.getByTestId('invite-onetime-token')).toHaveCount(0);
    await expect(page.getByTestId('team-feedback-banner')).toHaveCount(0);
    await expect(page.getByTestId('invite-member-btn')).toHaveCount(0);
    await expect(page.getByRole('button', { name: /Change role/i })).toHaveCount(0);
    await expect(page.getByRole('button', { name: /Revoke access/i })).toHaveCount(0);
    await expectNoHorizontalOverflow(page);

    // Switch via StoreSwitcher to Suspended store (Mira Handloom) -> navigate to Team
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Mira Handloom/ }).click();
    await expect(storeNav(page)).toBeVisible();
    const more3 = storeNav(page).getByRole('button', { name: 'More' });
    if (await more3.isVisible()) await more3.click();
    await page.getByRole('link', { name: 'Team', exact: true }).first().click();

    await expect(page.getByTestId('team-suspended-alert')).toBeVisible();
    await expect(
      page
        .getByTestId('team-roles-panel')
        .getByText('These are standard role permissions for approved stores. Store restrictions may limit access.'),
    ).toBeVisible();
    await expect(page.getByTestId('invite-preview-banner')).toHaveCount(0);
    await expect(page.getByTestId('team-feedback-banner')).toHaveCount(0);
    await expect(page.getByTestId('invite-member-btn')).toHaveCount(0);
    await expect(page.getByRole('button', { name: /Revoke invite/i })).toHaveCount(0);
    await expectNoHorizontalOverflow(page);

    // Staff -> denied + foreign store unavailable
    await page.evaluate(() => {
      window.sessionStorage.clear();
    });
    await enterAs(page, /Counter staff/);
    await page.goto(`/s/${INDIGO}/team`);
    await expect(page.getByText('Your role cannot open team management')).toBeVisible();
    await expectNoHorizontalOverflow(page);

    await page.goto(`/s/${KORA}/team`);
    await expect(page.getByText('This store is not available to your account')).toBeVisible();
  });

  test('supports empty invitations, FixtureBanner empty/error states, fragment token scrubbing, and signed-out login redirect invite acceptance (M5, L2)', async ({
    page,
  }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`/s/${SUTRA}/team`);
    await expect(page.getByText('No invitations yet')).toBeVisible();
    await expectNoHorizontalOverflow(page);

    // Scenario switching
    await page.getByLabel('Data state').selectOption('empty');
    await expect(page.getByText('No team members or invitations yet')).toBeVisible();
    await page.getByLabel('Data state').selectOption('error');
    await expect(page.getByText('Could not reach MYOON')).toBeVisible();
    await page.getByLabel('Data state').selectOption('ready');

    // Create invite for newcomer@fixture.invalid on Indigo Loom and capture fragment link
    await page.goto(`/s/${INDIGO}/team`);
    await page.getByTestId('invite-member-btn').click();
    const modal = page.getByTestId('invite-member-modal');
    await modal.getByLabel(/Teammate email/i).fill('newcomer@fixture.invalid');
    await modal.getByLabel(/Permitted role/i).selectOption('staff');
    await modal.getByTestId('submit-invite-btn').click();

    await expect(page.getByTestId('invite-preview-banner')).toBeVisible();
    const acceptHref = await page.getByRole('link', { name: 'Open synthetic accept link' }).getAttribute('href');
    expect(acceptHref).toMatch(/^\/accept-invite#storeId=devfx-indigo-loom&token=myoon_inv_/);
    const rawToken = (await page.getByTestId('invite-onetime-token').textContent())?.trim() ?? '';
    expect(rawToken).toMatch(/^myoon_inv_/);

    // Sign out within SPA (keeps shared fixture repository instance in memory)
    const more = storeNav(page).getByRole('button', { name: 'More' });
    if (await more.isVisible()) await more.click();
    await page.getByRole('button', { name: 'Sign out' }).first().click();
    await expect(page).toHaveURL(/\/sign-in$/);

    // Signed-out visitor follows fragment link via SPA history -> URL hash scrubbed immediately & preserved across login redirect (M5)
    const inviteFragmentUrl = acceptHref ?? `/accept-invite#storeId=${INDIGO}&token=${encodeURIComponent(rawToken)}`;
    await page.evaluate((url) => {
      window.history.pushState({}, '', url);
      window.dispatchEvent(new PopStateEvent('popstate'));
    }, inviteFragmentUrl);

    await expect(page.getByText('Sign in to open the seller portal')).toBeVisible();
    await expect(page).toHaveURL(/\/accept-invite$/);
    const signInHref = await page.getByRole('link', { name: 'Go to sign-in' }).getAttribute('href');
    expect(signInHref).toBe('/sign-in?returnTo=%2Faccept-invite');
    expect(signInHref).not.toContain(rawToken);
    expect(await page.evaluate(() => window.localStorage.length)).toBe(0);

    // Wrong account check (M3, M5): sign in as Counter staff -> lands on /accept-invite with pre-filled values,
    // submission rejects with generic error and never leaks the intended recipient email
    await page.getByRole('link', { name: 'Go to sign-in' }).click();
    await expect(page).toHaveURL(/\/sign-in\?returnTo=%2Faccept-invite$/);
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Counter staff/ }).click();

    await expect(page).toHaveURL(/\/accept-invite$/);
    await expect(page.getByLabel(/^Invitation token$/i)).toHaveValue(rawToken);
    await page.getByTestId('accept-invite-submit-btn').click();
    await expect(page.getByTestId('accept-invite-error')).toContainText(
      'This invitation cannot be accepted with the currently signed-in account.',
    );
    await expect(page.getByTestId('accept-invite-error')).not.toContainText('newcomer@fixture.invalid');

    // Sign out within SPA (clears stashed token intent while preserving in-memory fixture repo),
    // then follow signed-out link -> sign in as New account -> accepted (M5)
    await page.evaluate((storePath) => {
      window.history.pushState({}, '', storePath);
      window.dispatchEvent(new PopStateEvent('popstate'));
    }, `/s/${INDIGO}`);
    const staffMore = storeNav(page).getByRole('button', { name: 'More' });
    if (await staffMore.isVisible()) await staffMore.click();
    await page.getByRole('button', { name: 'Sign out' }).first().click();
    await expect(page).toHaveURL(/\/sign-in$/);

    await page.evaluate((url) => {
      window.history.pushState({}, '', url);
      window.dispatchEvent(new PopStateEvent('popstate'));
    }, inviteFragmentUrl);
    await page.getByRole('link', { name: 'Go to sign-in' }).click();
    await expect(page).toHaveURL(/\/sign-in\?returnTo=%2Faccept-invite$/);
    await openFixturePreview(page);
    await page.getByRole('button', { name: /New account/ }).click();

    await expect(page).toHaveURL(/\/accept-invite$/);
    await expect(page.getByRole('heading', { level: 1, name: 'Accept store invitation' })).toBeVisible();
    await expect(page.getByLabel(/Store ID/i)).toHaveValue(INDIGO);
    await expect(page.getByLabel(/^Invitation token$/i)).toHaveValue(rawToken);

    await page.getByTestId('accept-invite-submit-btn').click();
    await expect(page.getByTestId('invite-accepted-panel')).toContainText('Joined Indigo Loom Studio');
    await expectNoHorizontalOverflow(page);

    await page.getByTestId('open-joined-store-btn').click();
    await expect(page).toHaveURL(new RegExp(`/s/${INDIGO}$`));
    await expectOverview(page, 'Indigo Loom Studio');

    // Reload behavior & token cleanup (M5): fragment URL scrubs immediately and does not survive full reload
    await page.goto(`/accept-invite#storeId=${INDIGO}&token=myoon_inv_reload_cleanup_0001`);
    await expect(page).toHaveURL(/\/accept-invite$/);
    await expect(page.getByLabel(/^Invitation token$/i)).toHaveValue('myoon_inv_reload_cleanup_0001');
    await page.reload();
    await expect(page).toHaveURL(/\/accept-invite$/);
    await expect(page.getByLabel(/^Invitation token$/i)).toHaveValue('');
    expect(await page.evaluate(() => window.localStorage.length)).toBe(0);
  });

  test('renders roles matrix, member search filters, unclipped emails, responsive cards, and mobile bottom-nav clearance', async ({
    page,
  }, testInfo) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`/s/${INDIGO}/team`);

    await expect(page.getByRole('heading', { level: 1, name: 'Team management' })).toBeVisible();
    const membersPanel = page.getByTestId('team-members-panel');
    const invitationsPanel = page.getByTestId('team-invitations-panel');
    const rolesPanel = page.getByTestId('team-roles-panel');
    await expect(membersPanel).toBeVisible();
    await expect(invitationsPanel.getByRole('heading', { level: 2, name: 'Invitations' })).toBeVisible();
    await expect(invitationsPanel.getByText('Expires / resolved').first()).toBeVisible();
    await expect(rolesPanel).toBeVisible();
    await expect(
      rolesPanel.getByText('These are standard role permissions for approved stores. Store restrictions may limit access.'),
    ).toBeVisible();

    // Zero rounded status .badge pills anywhere inside .team-page
    const badgeCount = await page.locator('.team-page .badge').count();
    expect(badgeCount).toBe(0);

    // Member search + role filter + Reset
    await page.getByTestId('team-member-search').fill('karthik');
    await expect(membersPanel.getByText('Karthik Menon')).toBeVisible();
    await expect(membersPanel.getByText('Asha Nair')).toHaveCount(0);
    await page.getByRole('button', { name: 'Owner (1)' }).click();
    await expect(membersPanel.getByText('No matching team members')).toBeVisible();
    await page.getByRole('button', { name: 'Reset filters' }).click();
    await expect(membersPanel.getByText('Asha Nair')).toBeVisible();

    // Responsive verification: desktop uses .team-table, tablet & mobile use .team-card-grid without overflow
    if (testInfo.project.name === 'desktop-1280') {
      await expect(membersPanel.locator('.team-table')).toBeVisible();
    } else {
      await expect(membersPanel.locator('.team-card-grid')).toBeVisible();
    }

    await expectNoHorizontalOverflow(page);

    if (testInfo.project.name === 'mobile-360') {
      await page.evaluate(() => {
        window.scrollTo(0, document.body.scrollHeight);
      });
      const navBox = await storeNav(page).boundingBox();
      const lastCardBox = await page.getByTestId('team-audit-panel').boundingBox();
      expect(navBox).not.toBeNull();
      expect(lastCardBox).not.toBeNull();
      if (navBox !== null && lastCardBox !== null) {
        expect(lastCardBox.y + lastCardBox.height).toBeLessThanOrEqual(navBox.y + 1);
      }
    }
  });
});
