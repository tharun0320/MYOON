import { beforeEach, describe, expect, it } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import {
  RequestIdSchema,
  STORE_STAFF_ROLES,
  StoreIdSchema,
  TeamInviteEmailSchema,
  roleHasCapabilityHint,
} from '@myoon/contracts';
import { createFixtureBackend, createFixtureRepositories } from '../../fixtures';
import { clearStashedInviteIntent } from './pending-invite-intent';
import { TEAM_PERMISSION_MATRIX, roleAllowsMatrixRow } from './team-role-matrix';
import { renderApp } from '../../test/render-app';

const INDIGO = StoreIdSchema.parse('devfx-indigo-loom');
const KORA = StoreIdSchema.parse('devfx-kora-threads');
const MIRA = StoreIdSchema.parse('devfx-mira-handloom');
const SUTRA = StoreIdSchema.parse('devfx-sutra-lane');

beforeEach(() => {
  window.sessionStorage.clear();
  window.localStorage.clear();
  clearStashedInviteIntent();
});

describe('Team Management Screen (/s/:storeId/team, Stage S1B-4B-1)', () => {
  it('renders current team, all 4 invitation states, and audit log for an owner without partial tokens', async () => {
    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi' });

    expect(await screen.findByRole('heading', { level: 1, name: 'Team management' })).toBeInTheDocument();
    const membersPanel = await screen.findByTestId('team-members-panel');
    expect(within(membersPanel).getByText('Fixture Owner')).toBeInTheDocument();
    expect(within(membersPanel).getByText('Asha Nair')).toBeInTheDocument();
    expect(within(membersPanel).getByText('Fixture Staff')).toBeInTheDocument();
    expect(within(membersPanel).getByText('Protected owner')).toBeInTheDocument();

    const invitationsPanel = screen.getByTestId('team-invitations-panel');
    expect(within(invitationsPanel).getByText('meera.stylist@fixture.invalid')).toBeInTheDocument();
    expect(within(invitationsPanel).getByText('asha.manager@fixture.invalid')).toBeInTheDocument();
    expect(within(invitationsPanel).getByText('former.candidate@fixture.invalid')).toBeInTheDocument();
    expect(within(invitationsPanel).getByText('cancelled.invite@fixture.invalid')).toBeInTheDocument();
    // M4: no partial token suffix displayed
    expect(invitationsPanel).not.toHaveTextContent(/\*\*\*\*/);
    expect(invitationsPanel).toHaveTextContent(/Invitation sent/);

    expect(screen.getByTestId('team-audit-panel')).toBeInTheDocument();
    expect(screen.getByTestId('invite-member-btn')).toBeInTheDocument();
  });

  it('filters invitations by Pending, Accepted, Expired and Revoked states and preserves filter after revocation (L2)', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi' });

    const invitationsPanel = await screen.findByTestId('team-invitations-panel');
    await user.click(within(invitationsPanel).getByRole('button', { name: /^Expired/ }));
    expect(within(invitationsPanel).getByText('former.candidate@fixture.invalid')).toBeInTheDocument();
    expect(within(invitationsPanel).queryByText('meera.stylist@fixture.invalid')).not.toBeInTheDocument();

    await user.click(within(invitationsPanel).getByRole('button', { name: /^Revoked/ }));
    expect(within(invitationsPanel).getByText('cancelled.invite@fixture.invalid')).toBeInTheDocument();
    expect(within(invitationsPanel).queryByText('former.candidate@fixture.invalid')).not.toBeInTheDocument();

    // L2: revoke while filtered to Pending -> Pending filter remains active and distinguishes empty filter match from no invitations yet
    const pendingBtn = within(invitationsPanel).getByRole('button', { name: /^Pending/ });
    await user.click(pendingBtn);
    await user.click(within(invitationsPanel).getByRole('button', { name: 'Revoke invite for meera.stylist@fixture.invalid' }));
    expect(await screen.findByTestId('team-feedback-banner')).toHaveTextContent(
      'Revoked pending invitation for meera.stylist@fixture.invalid.',
    );
    expect(within(invitationsPanel).getByRole('button', { name: /^Pending \(0\)/ })).toHaveAttribute('aria-pressed', 'true');
    expect(within(invitationsPanel).getByText('No pending invitations')).toBeInTheDocument();
    expect(within(invitationsPanel).getByText(/No invitations match this filter/i)).toBeInTheDocument();
  });

  it('invites a member, shows one-time synthetic token preview, blocks duplicate invite, revokes invite, changes role, and revokes access', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi' });
    await screen.findByTestId('team-members-panel');

    // Open invite modal & validate bad email first
    await user.click(screen.getByTestId('invite-member-btn'));
    const modal = await screen.findByTestId('invite-member-modal');
    await user.click(within(modal).getByTestId('submit-invite-btn'));
    expect(within(modal).getByText(/Enter a valid email address/i)).toBeInTheDocument();

    // Create invite for newcomer@fixture.invalid as Manager
    await user.type(within(modal).getByLabelText(/Teammate email/i), 'newcomer@fixture.invalid');
    await user.selectOptions(within(modal).getByLabelText(/Permitted role/i), 'manager');
    await user.click(within(modal).getByTestId('submit-invite-btn'));

    // Modal closes and one-time synthetic token banner appears
    await waitFor(() => {
      expect(screen.queryByTestId('invite-member-modal')).not.toBeInTheDocument();
    });
    const previewBanner = await screen.findByTestId('invite-preview-banner');
    expect(within(previewBanner).getByText(/newcomer@fixture\.invalid/)).toBeInTheDocument();
    expect(within(previewBanner).getByTestId('invite-onetime-token').textContent).toMatch(/^myoon_inv_/);

    // Dismiss one-time banner
    await user.click(within(previewBanner).getByRole('button', { name: 'Dismiss preview' }));
    expect(screen.queryByTestId('invite-preview-banner')).not.toBeInTheDocument();

    // Duplicate pending invite is rejected inside modal
    await user.click(screen.getByTestId('invite-member-btn'));
    const dupModal = await screen.findByTestId('invite-member-modal');
    await user.type(within(dupModal).getByLabelText(/Teammate email/i), 'newcomer@fixture.invalid');
    await user.click(within(dupModal).getByTestId('submit-invite-btn'));
    expect(await within(dupModal).findByTestId('invite-error-alert')).toHaveTextContent(/pending invitation already exists/i);
    await user.click(within(dupModal).getByRole('button', { name: 'Cancel' }));

    // Revoke pending invitation for newcomer@fixture.invalid
    await user.click(screen.getByRole('button', { name: 'Revoke invite for newcomer@fixture.invalid' }));
    expect(await screen.findByTestId('team-feedback-banner')).toHaveTextContent(
      'Revoked pending invitation for newcomer@fixture.invalid.',
    );

    // Change role for Karthik Menon (Staff -> Manager)
    await user.click(screen.getByRole('button', { name: 'Change role for Karthik Menon' }));
    const roleModal = await screen.findByTestId('role-change-modal');
    await user.selectOptions(within(roleModal).getByLabelText(/New role/i), 'manager');
    await user.click(within(roleModal).getByTestId('confirm-role-btn'));
    expect(await screen.findByTestId('team-feedback-banner')).toHaveTextContent("Updated Karthik Menon's role to Manager.");

    // Revoke access for Karthik Menon
    await user.click(screen.getByRole('button', { name: 'Revoke access for Karthik Menon' }));
    const revokeModal = await screen.findByTestId('revoke-member-modal');
    await user.click(within(revokeModal).getByTestId('confirm-revoke-member-btn'));
    expect(await screen.findByTestId('team-feedback-banner')).toHaveTextContent('Revoked store access for Karthik Menon.');
    expect(within(screen.getByTestId('team-members-panel')).queryByText('Karthik Menon')).not.toBeInTheDocument();
  });

  it('preserves modal inputs, shows REVISION_MISMATCH alerts, handles unavailable targets, and allows explicit retry across all 3 modals (H1)', async () => {
    const user = userEvent.setup();
    const backend = createFixtureBackend({ latencyMs: 0 });
    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi', repositories: backend.repositories });
    await screen.findByTestId('team-members-panel');

    // 1. InviteMemberModal conflict preservation + retry
    await user.click(screen.getByTestId('invite-member-btn'));
    const inviteModal = await screen.findByTestId('invite-member-modal');
    const emailInput = within(inviteModal).getByLabelText(/Teammate email/i);
    const roleSelect = within(inviteModal).getByLabelText(/Permitted role/i);
    await user.type(emailInput, 'conflict.retry@fixture.invalid');
    await user.selectOptions(roleSelect, 'manager');

    const revAfterBump1 = backend.teamActors.bumpRevision(INDIGO);
    await user.click(within(inviteModal).getByTestId('submit-invite-btn'));

    const inviteAlert = await within(inviteModal).findByTestId('invite-error-alert');
    await waitFor(() => {
      expect(inviteAlert).toHaveTextContent('The latest team details are now loaded.');
      expect(within(inviteModal).getByTestId('submit-invite-btn')).toHaveAttribute('data-team-revision', String(revAfterBump1));
    });
    expect(emailInput).toHaveValue('conflict.retry@fixture.invalid');
    expect(roleSelect).toHaveValue('manager');
    expect(within(inviteModal).getByTestId('submit-invite-btn')).toHaveTextContent('Retry invitation');

    await user.click(within(inviteModal).getByTestId('submit-invite-btn'));
    await waitFor(() => {
      expect(screen.queryByTestId('invite-member-modal')).not.toBeInTheDocument();
    });
    expect(await screen.findByTestId('invite-preview-banner')).toHaveTextContent('conflict.retry@fixture.invalid');
    await user.click(screen.getByRole('button', { name: 'Dismiss preview' }));

    // 2. RoleChangeModal conflict preservation + retry
    await user.click(screen.getByRole('button', { name: 'Change role for Karthik Menon' }));
    const roleModal = await screen.findByTestId('role-change-modal');
    await user.selectOptions(within(roleModal).getByLabelText(/New role/i), 'manager');
    const revAfterBump2 = backend.teamActors.bumpRevision(INDIGO);
    await user.click(within(roleModal).getByTestId('confirm-role-btn'));

    const roleAlert = await within(roleModal).findByTestId('role-error-alert');
    await waitFor(() => {
      expect(roleAlert).toHaveTextContent('The latest team details are now loaded.');
      expect(within(roleModal).getByTestId('confirm-role-btn')).toHaveAttribute('data-team-revision', String(revAfterBump2));
    });
    expect(within(roleModal).getByLabelText(/New role/i)).toHaveValue('manager');
    await user.click(within(roleModal).getByTestId('confirm-role-btn'));
    await waitFor(() => {
      expect(screen.queryByTestId('role-change-modal')).not.toBeInTheDocument();
    });
    expect(await screen.findByTestId('team-feedback-banner')).toHaveTextContent("Updated Karthik Menon's role to Manager.");

    // 3. RevokeMemberModal conflict preservation + retry on Asha Nair, and external removal disabling on Karthik Menon
    await user.click(screen.getByRole('button', { name: 'Revoke access for Asha Nair' }));
    const revokeModal = await screen.findByTestId('revoke-member-modal');
    const revAfterBump3 = backend.teamActors.bumpRevision(INDIGO);
    await user.click(within(revokeModal).getByTestId('confirm-revoke-member-btn'));

    const revokeAlert = await within(revokeModal).findByTestId('revoke-error-alert');
    await waitFor(() => {
      expect(revokeAlert).toHaveTextContent('The latest team details are now loaded.');
      expect(within(revokeModal).getByTestId('confirm-revoke-member-btn')).toHaveAttribute('data-team-revision', String(revAfterBump3));
    });
    await user.click(within(revokeModal).getByTestId('confirm-revoke-member-btn'));
    await waitFor(() => {
      expect(screen.queryByTestId('revoke-member-modal')).not.toBeInTheDocument();
    });

    // External member removal while RoleChangeModal is open disables action and explains why
    await user.click(screen.getByRole('button', { name: 'Change role for Karthik Menon' }));
    const staleRoleModal = await screen.findByTestId('role-change-modal');
    await user.selectOptions(within(staleRoleModal).getByLabelText(/New role/i), 'staff');
    backend.teamActors.externalRemoveMember(INDIGO, '00000000-0000-4000-8000-00000000e104');
    await user.click(within(staleRoleModal).getByTestId('confirm-role-btn'));

    expect(await within(staleRoleModal).findByTestId('role-target-unavailable-alert')).toHaveTextContent(
      /no longer an active member/i,
    );
    expect(within(staleRoleModal).getByTestId('confirm-role-btn')).toBeDisabled();
  });

  it('refreshes sellerContext and removes privileged UI after STORE_SUSPENDED or external membership revocation (M1)', async () => {
    const user = userEvent.setup();
    const backend = createFixtureBackend({ latencyMs: 0 });
    const suspendView = await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi', repositories: backend.repositories });
    await screen.findByTestId('team-members-panel');

    // Simulate platform suspension while owner has InviteMemberModal open
    await user.click(screen.getByTestId('invite-member-btn'));
    const modal = await screen.findByTestId('invite-member-modal');
    await user.type(within(modal).getByLabelText(/Teammate email/i), 'suspended.attempt@fixture.invalid');
    backend.teamActors.setStoreStatus(INDIGO, 'suspended');
    await user.click(within(modal).getByTestId('submit-invite-btn'));

    await waitFor(() => {
      expect(screen.getByTestId('team-suspended-alert')).toBeInTheDocument();
    });
    expect(screen.queryByTestId('invite-member-modal')).not.toBeInTheDocument();
    expect(screen.queryByTestId('invite-member-btn')).not.toBeInTheDocument();
    suspendView.unmount();

    // Demote/remove the active member externally while viewing Team -> access is revoked cleanly after refetch
    const backend2 = createFixtureBackend({ latencyMs: 0 });
    await renderApp(`/s/${KORA}/team`, { persona: 'owner-multi', repositories: backend2.repositories });
    expect(await screen.findByTestId('team-manager-readonly-alert')).toBeInTheDocument();
    backend2.teamActors.externalRemoveMember(KORA, '00000000-0000-4000-8000-00000000e202');

    // Trigger snapshot refetch via Scenario toggle; StoreScope must evict Kora access
    await user.selectOptions(screen.getByLabelText('Data state'), 'ready');
    expect(await screen.findByText('This store is not available to your account')).toBeInTheDocument();
  });

  it('isolates store-specific TeamPage state when switching from Store A owner to manager or suspended Store C (M2)', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi' });
    await screen.findByTestId('team-members-panel');

    // Create one-time invite and feedback on Indigo Loom
    await user.click(screen.getByTestId('invite-member-btn'));
    const modal = await screen.findByTestId('invite-member-modal');
    await user.type(within(modal).getByLabelText(/Teammate email/i), 'store.a.only@fixture.invalid');
    await user.click(within(modal).getByTestId('submit-invite-btn'));
    expect(await screen.findByTestId('invite-preview-banner')).toBeInTheDocument();
    expect(screen.getByTestId('team-feedback-banner')).toBeInTheDocument();

    // Switch to Store B (Kora Threads, manager read-only)
    await router.navigate(`/s/${KORA}/team`);
    expect(await screen.findByTestId('team-manager-readonly-alert')).toBeInTheDocument();
    expect(screen.queryByTestId('invite-preview-banner')).not.toBeInTheDocument();
    expect(screen.queryByTestId('invite-onetime-token')).not.toBeInTheDocument();
    expect(screen.queryByTestId('team-feedback-banner')).not.toBeInTheDocument();

    // Switch to Store C (Mira Handloom, suspended)
    await router.navigate(`/s/${MIRA}/team`);
    expect(await screen.findByTestId('team-suspended-alert')).toBeInTheDocument();
    expect(screen.queryByTestId('invite-preview-banner')).not.toBeInTheDocument();
    expect(screen.queryByTestId('team-feedback-banner')).not.toBeInTheDocument();
  });

  it('renders read-only team view for manager and suspended store without admin controls', async () => {
    await renderApp(`/s/${KORA}/team`, { persona: 'owner-multi' });
    expect(await screen.findByTestId('team-manager-readonly-alert')).toBeInTheDocument();
    expect(screen.queryByTestId('invite-member-btn')).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /Change role/i })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /Revoke access/i })).not.toBeInTheDocument();

    await renderApp(`/s/${MIRA}/team`, { persona: 'owner-multi' });
    expect(await screen.findByTestId('team-suspended-alert')).toBeInTheDocument();
    expect(screen.queryByTestId('invite-member-btn')).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /Change role/i })).not.toBeInTheDocument();
  });

  it('denies team access to staff and returns store unavailable on foreign stores', async () => {
    await renderApp(`/s/${INDIGO}/team`, { persona: 'staff-single' });
    expect(await screen.findByText('Your role cannot open team management')).toBeInTheDocument();

    await renderApp(`/s/${KORA}/team`, { persona: 'staff-single' });
    expect(await screen.findByText('This store is not available to your account')).toBeInTheDocument();
  });

  it('handles pending store empty invitations, fixture empty scenario, and fixture error scenario', async () => {
    await renderApp(`/s/${SUTRA}/team`, { persona: 'owner-multi' });
    expect(await screen.findByText('No invitations yet')).toBeInTheDocument();

    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi', scenario: 'empty' });
    expect(await screen.findByText('No team members or invitations yet')).toBeInTheDocument();

    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi', scenario: 'error' });
    expect(await screen.findByText('Could not reach MYOON')).toBeInTheDocument();
  });

  it('scrubs URL invitation tokens, preserves pre-login intent cleanly, clears rejected/accepted tokens, and handles route navigation (M5)', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const initial = await repositories.team.getTeam(INDIGO);
    const invite = await repositories.team.inviteMember({
      storeId: INDIGO,
      email: TeamInviteEmailSchema.parse('newcomer@fixture.invalid'),
      role: 'staff',
      expectedRevision: initial.teamRevision,
      requestId: RequestIdSchema.parse('00000000-0000-4000-8000-000000000077'),
    });

    // Wrong user cannot accept -> error never exposes target email, token is cleared from input & URL is scrubbed
    await repositories.fixtureControls?.startSession('applicant');
    const mismatchView = await renderApp(invite.syntheticInvitePath, { repositories });
    await waitFor(() => {
      expect(mismatchView.router.state.location.hash).toBe('');
      expect(mismatchView.router.state.location.search).toBe('');
    });
    expect(await screen.findByLabelText(/^Invitation token$/i)).toHaveValue(invite.syntheticOneTimeToken);
    await user.click(screen.getByTestId('accept-invite-submit-btn'));
    const mismatchErr = await screen.findByTestId('accept-invite-error');
    expect(mismatchErr).toHaveTextContent('This invitation cannot be accepted with the currently signed-in account.');
    expect(mismatchErr).not.toHaveTextContent('newcomer@fixture.invalid');
    expect(screen.getByLabelText(/^Invitation token$/i)).toHaveValue('');

    // Unauthenticated visitor opening fragment link: URL is scrubbed, Sign-in link carries clean returnTo without token, nothing stored in localStorage/sessionStorage
    await repositories.session.signOut();
    mismatchView.unmount();

    const guestView = await renderApp(invite.syntheticInvitePath, { repositories });
    await waitFor(() => {
      expect(guestView.router.state.location.hash).toBe('');
    });
    const signInLink = await screen.findByRole('link', { name: 'Go to sign-in' });
    expect(signInLink).toHaveAttribute('href', '/sign-in?returnTo=%2Faccept-invite');
    expect(window.localStorage.length).toBe(0);
    expect(window.sessionStorage.getItem('token')).toBeNull();

    // Sign in as Newcomer -> redirects to /accept-invite with stashed params pre-filled cleanly
    await user.click(signInLink);
    await user.click(await screen.findByRole('button', { name: /New account/ }));
    expect(await screen.findByRole('heading', { level: 1, name: 'Accept store invitation' })).toBeInTheDocument();
    expect(screen.getByLabelText(/^Invitation token$/i)).toHaveValue(invite.syntheticOneTimeToken);

    // Navigating to a second invite link updates form state & scrubs URL before submitting
    await guestView.router.navigate(`/accept-invite#storeId=${INDIGO}&token=${encodeURIComponent(invite.syntheticOneTimeToken)}`);
    await waitFor(() => {
      expect(guestView.router.state.location.hash).toBe('');
    });

    await user.click(screen.getByTestId('accept-invite-submit-btn'));
    expect(await screen.findByTestId('invite-accepted-panel')).toHaveTextContent('Joined Indigo Loom Studio');
  });

  it('renders plain-language roles matrix matching contracts and dot-status text without rounded status pills', async () => {
    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi' });
    const rolesPanel = await screen.findByTestId('team-roles-panel');

    for (const row of TEAM_PERMISSION_MATRIX) {
      expect(within(rolesPanel).getByText(row.area)).toBeInTheDocument();
      for (const role of STORE_STAFF_ROLES) {
        expect(roleAllowsMatrixRow(row, role)).toBe(roleHasCapabilityHint(role, row.capability, 'approved'));
      }
    }
    expect(TEAM_PERMISSION_MATRIX.filter((r) => r.owner).length).toBe(10);
    expect(TEAM_PERMISSION_MATRIX.filter((r) => r.manager).length).toBe(8);
    expect(TEAM_PERMISSION_MATRIX.filter((r) => r.staff).length).toBe(2);
    expect(
      within(rolesPanel).getByText('These are standard role permissions for approved stores. Store restrictions may limit access.'),
    ).toBeInTheDocument();

    const sectionNav = screen.getByRole('navigation', { name: 'Team sections' });
    expect(within(sectionNav).getByRole('link', { name: /^Invitations/ })).toBeInTheDocument();
    expect(within(sectionNav).queryByRole('link', { name: /^Pending invitations/ })).not.toBeInTheDocument();

    const invitationsPanel = screen.getByTestId('team-invitations-panel');
    expect(within(invitationsPanel).getByRole('heading', { level: 2, name: 'Invitations' })).toBeInTheDocument();
    expect(within(invitationsPanel).getByRole('columnheader', { name: 'Expires / resolved' })).toBeInTheDocument();
    expect(within(invitationsPanel).getAllByText('Expires').length).toBeGreaterThanOrEqual(1);
    expect(within(invitationsPanel).getAllByText('Accepted').length).toBeGreaterThanOrEqual(1);
    expect(within(invitationsPanel).getAllByText('Expired').length).toBeGreaterThanOrEqual(1);
    expect(within(invitationsPanel).getAllByText('Revoked').length).toBeGreaterThanOrEqual(1);

    // Approved MYOON visual contract: zero rounded colored .badge pills on Team Management
    const teamPage = document.querySelector('.team-page');
    expect(teamPage).not.toBeNull();
    expect(teamPage?.querySelectorAll('.badge').length ?? 0).toBe(0);
    expect(within(screen.getByTestId('team-members-panel')).getByText('You')).toBeInTheDocument();
    expect(within(screen.getByTestId('team-members-panel')).getAllByText('Active').length).toBeGreaterThanOrEqual(1);
  });

  it('supports member search, role filtering, live invite/role permission previews, and reset filters', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi' });
    const membersPanel = await screen.findByTestId('team-members-panel');

    // Filter by search query
    const searchInput = within(membersPanel).getByTestId('team-member-search');
    await user.type(searchInput, 'asha');
    expect(within(membersPanel).getByText('Asha Nair')).toBeInTheDocument();
    expect(within(membersPanel).queryByText('Karthik Menon')).not.toBeInTheDocument();

    // Combine with role filter -> empty filtered state + reset
    await user.click(within(membersPanel).getByRole('button', { name: /^Staff \(/ }));
    expect(within(membersPanel).getByText('No matching team members')).toBeInTheDocument();
    await user.click(within(membersPanel).getByRole('button', { name: 'Reset filters' }));
    expect(within(membersPanel).getByText('Karthik Menon')).toBeInTheDocument();

    // Invite modal live role permission summary updates Staff -> Manager
    await user.click(screen.getByTestId('invite-member-btn'));
    const inviteModal = await screen.findByTestId('invite-member-modal');
    expect(within(inviteModal).getByTestId('invite-role-preview')).toHaveTextContent('Staff permissions');
    await user.selectOptions(within(inviteModal).getByLabelText(/Permitted role/i), 'manager');
    expect(within(inviteModal).getByTestId('invite-role-preview')).toHaveTextContent('Manager permissions');
    expect(within(inviteModal).getByTestId('invite-role-preview')).toHaveTextContent('Products & catalog');
    await user.click(within(inviteModal).getByRole('button', { name: 'Cancel' }));

    // Role change modal live permission differences (Staff -> Manager shows gained access)
    await user.click(within(membersPanel).getByRole('button', { name: 'Change role for Karthik Menon' }));
    const roleModal = await screen.findByTestId('role-change-modal');
    expect(within(roleModal).getByTestId('role-permission-diff')).toHaveTextContent(/Select Manager above/i);
    await user.selectOptions(within(roleModal).getByLabelText(/New role/i), 'manager');
    expect(within(roleModal).getByTestId('role-permission-diff')).toHaveTextContent(/Access gained/i);
    expect(within(roleModal).getByTestId('role-permission-diff')).toHaveTextContent('Products & catalog');
    await user.click(within(roleModal).getByRole('button', { name: 'Cancel' }));

    // Revoke confirmation clarifies impact and affected store
    await user.click(within(membersPanel).getByRole('button', { name: 'Revoke access for Karthik Menon' }));
    const revokeModal = await screen.findByTestId('revoke-member-modal');
    expect(revokeModal).toHaveTextContent('Remove this team member?');
    expect(revokeModal).toHaveTextContent('Indigo Loom Studio');
    await user.click(within(revokeModal).getByRole('button', { name: 'Cancel' }));
  });

  it('prevents stale delayed responses from leaking members across rapid store and account switches', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 60 });
    const { router } = await renderApp(`/s/${INDIGO}/team`, { persona: 'owner-multi', repositories });
    const indigoPanel = await screen.findByTestId('team-members-panel');
    expect(within(indigoPanel).getByText('Karthik Menon')).toBeInTheDocument();

    // Open modal before switching store so reset on key change is verified too
    await user.click(screen.getByTestId('invite-member-btn'));
    expect(await screen.findByTestId('invite-member-modal')).toBeInTheDocument();

    // Trigger rapid store switch A -> C (suspended) -> B (Kora, manager read-only) while delayed loads resolve
    void router.navigate(`/s/${MIRA}/team`);
    await router.navigate(`/s/${KORA}/team`);

    await waitFor(() => {
      expect(screen.queryByTestId('invite-member-modal')).not.toBeInTheDocument();
    });
    expect(screen.queryByText('Karthik Menon')).not.toBeInTheDocument();

    expect(await screen.findByTestId('team-manager-readonly-alert')).toBeInTheDocument();
    const koraPanel = await screen.findByTestId('team-members-panel');
    expect(within(koraPanel).queryByText('Karthik Menon')).not.toBeInTheDocument();
    expect(within(koraPanel).queryByText('Asha Nair')).not.toBeInTheDocument();

    // Switch account via UI Sign out -> Counter staff -> navigate to /team -> blocked cleanly
    const signOutButtons = screen.getAllByRole('button', { name: 'Sign out' });
    const firstSignOut = signOutButtons[0];
    if (firstSignOut === undefined) throw new Error('Expected Sign out button');
    await user.click(firstSignOut);
    await user.click(await screen.findByText('Open fixture preview'));
    await user.click(await screen.findByRole('button', { name: /Counter staff/ }));
    await router.navigate(`/s/${INDIGO}/team`);
    expect(await screen.findByText('Your role cannot open team management')).toBeInTheDocument();
    expect(screen.queryByTestId('team-members-panel')).not.toBeInTheDocument();
  });

  it('enforces protected owner and non-owner privilege boundaries at the repository layer', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const indigo = await repositories.team.getTeam(INDIGO);
    const ownerMember = indigo.members.find((m) => m.role === 'owner');
    const staffMember = indigo.members.find((m) => m.displayName === 'Karthik Menon');
    if (ownerMember === undefined || staffMember === undefined) {
      throw new Error('Expected owner and staff members in seed');
    }

    await expect(
      repositories.team.removeMember({
        storeId: INDIGO,
        memberId: ownerMember.memberId,
        expectedRevision: indigo.teamRevision,
        requestId: RequestIdSchema.parse('00000000-0000-4000-8000-000000000091'),
      }),
    ).rejects.toMatchObject({ kind: 'business_rule' });

    // Switch to counter staff and verify direct write calls are rejected
    await repositories.fixtureControls?.startSession('staff-single');
    await expect(
      repositories.team.setMemberRole({
        storeId: INDIGO,
        memberId: staffMember.memberId,
        role: 'manager',
        expectedRevision: indigo.teamRevision,
        requestId: RequestIdSchema.parse('00000000-0000-4000-8000-000000000092'),
      }),
    ).rejects.toMatchObject({ kind: 'unauthorised' });
  });
});
