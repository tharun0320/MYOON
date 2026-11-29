import { useId, useState } from 'react';
import { Link } from 'react-router';
import {
  STORE_STAFF_ROLES,
  TEAM_INVITATION_STATUSES,
  TEAM_INVITATION_STATUS_LABELS,
  TEAM_ROLE_LABELS,
  type CreateTeamInvitationResult,
  type StoreStaffRole,
  type TeamAuditAction,
  type TeamInvitation,
  type TeamInvitationStatus,
  type TeamMember,
  type TeamMemberId,
} from '@myoon/contracts';
import '../../../shared/styles/team.css';
import { useRepositories } from '../../../app/repositories';
import { formatDate, formatDateTime, pluralise } from '../../../shared/lib/format';
import { useMediaQuery } from '../../../shared/lib/use-media-query';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { EmptyState, ErrorState, LoadingState, PermissionDeniedState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import {
  describeTeamError,
  newTeamRequestId,
  useRevokeInvitationMutation,
  useTeamSnapshot,
} from '../team-queries';
import {
  TEAM_PERMISSION_MATRIX,
  TEAM_ROLE_SUMMARIES,
  roleAllowsMatrixRow,
} from '../team-role-matrix';
import { InviteMemberModal } from './InviteMemberModal';
import { RevokeMemberModal } from './RevokeMemberModal';
import { RoleChangeModal } from './RoleChangeModal';

export const TEAM_CARDS_MEDIA_QUERY = '(max-width: 1220px)';
export const TEAM_MATRIX_CARDS_MEDIA_QUERY = '(max-width: 640px)';

type InvitationFilter = 'all' | TeamInvitationStatus;
type MemberRoleFilter = 'all' | StoreStaffRole;

interface SelectedMemberTarget {
  readonly memberId: TeamMemberId;
  readonly fallback: TeamMember;
}

type TeamStatusTone = 'active' | 'pending' | 'accepted' | 'expired' | 'revoked' | 'brand';

const AUDIT_META: Readonly<Record<TeamAuditAction, { label: string; tone: TeamStatusTone }>> = {
  'team.invite_created': { label: 'Invite sent', tone: 'brand' },
  'team.invite_revoked': { label: 'Invite revoked', tone: 'revoked' },
  'team.invite_accepted': { label: 'Invite accepted', tone: 'accepted' },
  'team.role_changed': { label: 'Role changed', tone: 'pending' },
  'team.member_removed': { label: 'Access revoked', tone: 'revoked' },
};

function memberInitials(displayName: string): string {
  const parts = displayName.trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return 'TM';
  const first = parts[0]?.[0] ?? '';
  const second = parts.length > 1 ? (parts[parts.length - 1]?.[0] ?? '') : (parts[0]?.[1] ?? '');
  return `${first}${second}`.toUpperCase();
}

type InvitationResolutionPrefix = 'Expires' | 'Accepted' | 'Expired' | 'Revoked';

function invitationResolutionParts(inv: TeamInvitation): {
  readonly prefix: InvitationResolutionPrefix;
  readonly value: string;
} {
  if (inv.status === 'accepted' && inv.acceptedAt !== null) {
    return { prefix: 'Accepted', value: formatDateTime(inv.acceptedAt) };
  }
  if (inv.status === 'revoked' && inv.revokedAt !== null) {
    return { prefix: 'Revoked', value: formatDateTime(inv.revokedAt) };
  }
  if (inv.status === 'expired') {
    return { prefix: 'Expired', value: formatDate(inv.expiresAt) };
  }
  return { prefix: 'Expires', value: formatDate(inv.expiresAt) };
}

function InvitationResolutionDate({ inv }: { inv: TeamInvitation }) {
  const { prefix, value } = invitationResolutionParts(inv);
  return (
    <span className="team-resolution">
      <span className="team-resolution__label">{prefix}</span>{' '}
      <span className="team-date team-resolution__value">{value}</span>
    </span>
  );
}

function StatusDotText({ tone, label }: { tone: TeamStatusTone; label: string }) {
  return (
    <span className={`team-status team-status--${tone}`}>
      <span className="team-status__dot" aria-hidden="true" />
      <span>{label}</span>
    </span>
  );
}

export function TeamPage() {
  const { session, membership } = useActiveStore();
  // Isolate and reset all store/account-scoped transient UI state whenever userId or storeId changes (M2).
  return <TeamStoreView key={`${session.userId}:${membership.storeId}`} />;
}

function TeamStoreView() {
  const { session, membership, basePath, can } = useActiveStore();
  const { mode } = useRepositories();
  const canViewTeam = can('team.view');
  const useCards = useMediaQuery(TEAM_CARDS_MEDIA_QUERY);
  const useMatrixCards = useMediaQuery(TEAM_MATRIX_CARDS_MEDIA_QUERY);
  const searchInputId = useId();

  const teamQuery = useTeamSnapshot(membership.storeId, canViewTeam);
  const revokeInviteMutation = useRevokeInvitationMutation(membership.storeId);

  const [inviteOpen, setInviteOpen] = useState(false);
  const [roleTarget, setRoleTarget] = useState<SelectedMemberTarget | null>(null);
  const [removeTarget, setRemoveTarget] = useState<SelectedMemberTarget | null>(null);
  const [memberSearch, setMemberSearch] = useState('');
  const [memberRoleFilter, setMemberRoleFilter] = useState<MemberRoleFilter>('all');
  const [inviteFilter, setInviteFilter] = useState<InvitationFilter>('all');
  const [oneTimeInvite, setOneTimeInvite] = useState<CreateTeamInvitationResult | null>(null);
  const [revokingInviteId, setRevokingInviteId] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<{ tone: 'success' | 'warning' | 'error'; message: string } | null>(null);

  const isFixtureSession = !(import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') && mode === 'fixtures';

  if (!canViewTeam) {
    return (
      <div className="team-page">
        <PageHeader
          title="Team management"
          lede="Manage your store's team members and their access to MYOON."
        />
        <section className="team-section-card">
          <PermissionDeniedState what="team management" storePath={basePath} />
        </section>
      </div>
    );
  }

  // Never render cached team data for another storeId while fetching a newly selected store.
  const snapshot = teamQuery.data?.storeId === membership.storeId ? teamQuery.data : undefined;
  const members = snapshot?.members ?? [];
  const invitations = snapshot?.invitations ?? [];
  const auditLog = snapshot?.auditLog ?? [];
  const canManage =
    can('team.manage') && (snapshot?.canManageTeam ?? false) && snapshot?.storeId === membership.storeId;

  const visibleOneTimeInvite =
    isFixtureSession && canManage && oneTimeInvite !== null && oneTimeInvite.invitation.storeId === membership.storeId
      ? oneTimeInvite
      : null;

  const liveRoleMember =
    roleTarget !== null ? (members.find((m) => m.memberId === roleTarget.memberId) ?? null) : null;
  const liveRemoveMember =
    removeTarget !== null ? (members.find((m) => m.memberId === removeTarget.memberId) ?? null) : null;

  const normalizedQuery = memberSearch.trim().toLowerCase();
  const filteredMembers = members.filter((member) => {
    if (memberRoleFilter !== 'all' && member.role !== memberRoleFilter) return false;
    if (normalizedQuery === '') return true;
    return (
      member.displayName.toLowerCase().includes(normalizedQuery) ||
      member.email.toLowerCase().includes(normalizedQuery)
    );
  });

  const pendingInvitationsCount = invitations.filter((inv) => inv.status === 'pending').length;
  const filteredInvitations =
    inviteFilter === 'all' ? invitations : invitations.filter((inv) => inv.status === inviteFilter);

  async function handleRevokeInvite(invitation: TeamInvitation) {
    if (snapshot === undefined || !canManage) return;
    setFeedback(null);
    setRevokingInviteId(invitation.invitationId);
    try {
      await revokeInviteMutation.mutateAsync({
        storeId: membership.storeId,
        invitationId: invitation.invitationId,
        expectedRevision: snapshot.teamRevision,
        requestId: newTeamRequestId(),
      });
      setFeedback({
        tone: 'success',
        message: `Revoked pending invitation for ${invitation.email}.`,
      });
    } catch (error: unknown) {
      const described = describeTeamError(error);
      setFeedback({
        tone: described.tone === 'conflict' ? 'warning' : 'error',
        message: described.message,
      });
    } finally {
      setRevokingInviteId(null);
    }
  }

  function renderMemberActions(m: TeamMember) {
    if (m.role === 'owner' || m.userId === session.userId) {
      return <span className="team-protected-text">Protected owner</span>;
    }
    return (
      <div className="team-actions">
        <Button
          variant="secondary"
          size="sm"
          onClick={() => {
            setFeedback(null);
            setRoleTarget({ memberId: m.memberId, fallback: m });
          }}
          aria-label={`Change role for ${m.displayName}`}
          data-testid={`change-role-${m.memberId}`}
        >
          Change role
        </Button>
        <Button
          variant="danger"
          size="sm"
          className="team-revoke-btn"
          onClick={() => {
            setFeedback(null);
            setRemoveTarget({ memberId: m.memberId, fallback: m });
          }}
          aria-label={`Revoke access for ${m.displayName}`}
          data-testid={`remove-member-${m.memberId}`}
        >
          Revoke access
        </Button>
      </div>
    );
  }

  function renderInvitationAction(inv: TeamInvitation) {
    if (inv.status !== 'pending') {
      return <span className="team-muted">—</span>;
    }
    return (
      <Button
        variant="secondary"
        size="sm"
        disabled={revokingInviteId === inv.invitationId}
        onClick={() => {
          void handleRevokeInvite(inv);
        }}
        aria-label={`Revoke invite for ${inv.email}`}
        data-testid={`revoke-invite-${inv.invitationId}`}
      >
        {revokingInviteId === inv.invitationId ? 'Revoking…' : 'Revoke invite'}
      </Button>
    );
  }

  return (
    <div className="team-page">
      <div className="team-top-bar">
        <PageHeader
          title="Team management"
          lede="Manage your store's team members and their access to MYOON."
          actions={
            canManage ? (
              <Button
                onClick={() => {
                  setFeedback(null);
                  setInviteOpen(true);
                }}
                data-testid="invite-member-btn"
              >
                <Icon name="plus" size={16} />
                <span>Invite member</span>
              </Button>
            ) : undefined
          }
        />

        {isFixtureSession ? (
          <p className="team-session-note">
            <span className="team-status__dot team-status__dot--info" aria-hidden="true" />
            <span>
              Sample data preview — teammate invitations and role changes stay in this browser session; no real emails
              are sent.
            </span>
          </p>
        ) : null}
      </div>

      {teamQuery.isPending ? <LoadingState label="Loading team members and invitations" lines={4} /> : null}

      {teamQuery.isError ? (
        <ErrorState
          error={teamQuery.error}
          onRetry={() => {
            void teamQuery.refetch();
          }}
        />
      ) : null}

      {teamQuery.isSuccess && snapshot !== undefined ? (
        <div className="team-layout">
          {snapshot.storeStatus === 'suspended' ? (
            <div className="alert alert--critical" role="alert" data-testid="team-suspended-alert">
              <p>
                <strong>Store is suspended (read-only).</strong> You can inspect current team members and invitation
                history, but invitations, role changes and revocations are disabled while the store is suspended.
              </p>
            </div>
          ) : null}

          {!canManage && snapshot.storeStatus !== 'suspended' ? (
            <div className="alert alert--neutral" role="note" data-testid="team-manager-readonly-alert">
              <p>
                <strong>Manager read-only view.</strong> You can review who works in {snapshot.storeName} and check
                invitation status. Only the store owner can invite members, change roles or revoke access.
              </p>
            </div>
          ) : null}

          {canManage && (snapshot.storeStatus === 'pending' || snapshot.storeStatus === 'draft') ? (
            <div className="alert alert--neutral" role="note" data-testid="team-pending-store-alert">
              <p>
                <strong>Store review in progress.</strong> You can organize your store team for {snapshot.storeName}{' '}
                now. Order fulfilment permissions activate once MYOON approves the store.
              </p>
            </div>
          ) : null}

          {feedback !== null ? (
            <div
              className={`alert ${
                feedback.tone === 'success'
                  ? 'alert--success'
                  : feedback.tone === 'warning'
                    ? 'alert--warning'
                    : 'alert--critical'
              }`}
              role={feedback.tone === 'error' ? 'alert' : 'status'}
              data-testid="team-feedback-banner"
            >
              <p>{feedback.message}</p>
            </div>
          ) : null}

          {visibleOneTimeInvite !== null ? (
            <section
              className="team-preview-banner"
              aria-label="Simulated invitation preview"
              data-testid="invite-preview-banner"
            >
              <div className="team-preview-banner__head">
                <div>
                  <h2 className="team-preview-banner__title">
                    Simulated invitation created for {visibleOneTimeInvite.invitation.email}
                  </h2>
                  <p className="team-preview-banner__desc">
                    Role: {TEAM_ROLE_LABELS[visibleOneTimeInvite.invitation.role]} · Expires{' '}
                    {formatDateTime(visibleOneTimeInvite.invitation.expiresAt)} · No email service is connected in
                    preview mode, and this one-time token disappears once dismissed.
                  </p>
                </div>
                <Button
                  variant="secondary"
                  size="sm"
                  onClick={() => {
                    setOneTimeInvite(null);
                  }}
                >
                  Dismiss preview
                </Button>
              </div>

              <code className="team-preview-banner__code" data-testid="invite-onetime-token">
                {visibleOneTimeInvite.syntheticOneTimeToken}
              </code>

              <div className="team-preview-banner__actions">
                <Link to={visibleOneTimeInvite.syntheticInvitePath} className="btn btn--secondary btn--sm">
                  Open synthetic accept link
                </Link>
              </div>
            </section>
          ) : null}

          {members.length === 0 && invitations.length === 0 ? (
            <section className="team-section-card">
              <EmptyState
                icon="team"
                title="No team members or invitations yet"
                detail={<p>Invite a manager or counter staff member with an expiring invitation token.</p>}
                actions={
                  canManage ? (
                    <Button
                      onClick={() => {
                        setInviteOpen(true);
                      }}
                    >
                      Invite member
                    </Button>
                  ) : undefined
                }
              />
            </section>
          ) : (
            <>
              <nav className="team-section-nav" aria-label="Team sections">
                <a href="#team-members-section" className="team-section-nav__link">
                  <span>Team members</span>
                  <span className="team-section-nav__count">{members.length}</span>
                </a>
                <a href="#team-invitations-section" className="team-section-nav__link">
                  <span>Invitations</span>
                  <span className="team-section-nav__count">{invitations.length}</span>
                </a>
                <a href="#team-roles-section" className="team-section-nav__link">
                  <span>Roles and permissions</span>
                </a>
                <a href="#team-activity-section" className="team-section-nav__link">
                  <span>Recent activity</span>
                  <span className="team-section-nav__count">{auditLog.length}</span>
                </a>
              </nav>

              {/* Section 1: Team members */}
              <section
                id="team-members-section"
                className="team-section-card"
                aria-labelledby="team-members-heading"
                data-testid="team-members-panel"
              >
                <div className="team-section-card__head">
                  <div>
                    <h2 id="team-members-heading" className="team-section-card__title">
                      Team members
                    </h2>
                    <p className="team-section-card__subtitle">
                      Active accounts authorized to open {snapshot.storeName}.
                    </p>
                  </div>
                  <span className="team-section-card__aside">{pluralise(members.length, 'active member')}</span>
                </div>

                <div className="team-section-card__body">
                  <div className="team-toolbar">
                    <div className="team-search-wrap">
                      <label htmlFor={searchInputId} className="visually-hidden">
                        Search team members
                      </label>
                      <Icon name="search" size={16} className="team-search-wrap__icon" />
                      <input
                        id={searchInputId}
                        type="search"
                        className="team-search-input"
                        placeholder="Search by member name or email…"
                        value={memberSearch}
                        onChange={(e) => {
                          setMemberSearch(e.target.value);
                        }}
                        data-testid="team-member-search"
                      />
                    </div>

                    <div className="team-role-filter" role="group" aria-label="Filter team members by role">
                      {(
                        [
                          ['all', `All roles (${String(members.length)})`],
                          ...STORE_STAFF_ROLES.map(
                            (r): readonly [MemberRoleFilter, string] => [
                              r,
                              `${TEAM_ROLE_LABELS[r]} (${String(members.filter((m) => m.role === r).length)})`,
                            ],
                          ),
                        ] satisfies readonly (readonly [MemberRoleFilter, string])[]
                      ).map(([value, label]) => (
                        <button
                          key={value}
                          type="button"
                          className={`team-filter-btn ${memberRoleFilter === value ? 'team-filter-btn--active' : ''}`}
                          aria-pressed={memberRoleFilter === value}
                          onClick={() => {
                            setMemberRoleFilter(value);
                          }}
                        >
                          {label}
                        </button>
                      ))}
                    </div>
                  </div>

                  {filteredMembers.length === 0 ? (
                    <EmptyState
                      icon="search"
                      title="No matching team members"
                      detail={<p>No active team members match your current name search or role filter.</p>}
                      actions={
                        <Button
                          variant="secondary"
                          size="sm"
                          onClick={() => {
                            setMemberSearch('');
                            setMemberRoleFilter('all');
                          }}
                        >
                          Reset filters
                        </Button>
                      }
                    />
                  ) : useCards ? (
                    <div className="team-card-grid">
                      {filteredMembers.map((m) => (
                        <article key={m.memberId} className="team-card">
                          <div className="team-card__top">
                            <div className="team-person">
                              <span className={`team-avatar team-avatar--${m.role}`} aria-hidden="true">
                                {memberInitials(m.displayName)}
                              </span>
                              <div className="team-person__meta">
                                <span className="team-person__name">
                                  <span>{m.displayName}</span>
                                  {m.userId === session.userId ? <span className="team-you-tag">You</span> : null}
                                </span>
                              </div>
                            </div>
                            <StatusDotText tone={m.isActive ? 'active' : 'expired'} label={m.isActive ? 'Active' : 'Inactive'} />
                          </div>

                          <dl className="team-card__dl">
                            <div>
                              <dt>Email</dt>
                              <dd className="team-email">{m.email}</dd>
                            </div>
                            <div>
                              <dt>Role</dt>
                              <dd>{TEAM_ROLE_LABELS[m.role]}</dd>
                            </div>
                            <div>
                              <dt>Joined</dt>
                              <dd className="team-date">{formatDate(m.joinedAt)}</dd>
                            </div>
                          </dl>

                          {canManage ? <div className="team-card__foot">{renderMemberActions(m)}</div> : null}
                        </article>
                      ))}
                    </div>
                  ) : (
                    <div className="team-table-wrap">
                      <table className="team-table">
                        <caption className="visually-hidden">Store team members and assigned roles</caption>
                        <thead>
                          <tr>
                            <th scope="col">Member</th>
                            <th scope="col">Email</th>
                            <th scope="col">Role</th>
                            <th scope="col">Status</th>
                            <th scope="col">Joined</th>
                            {canManage ? <th scope="col">Actions</th> : null}
                          </tr>
                        </thead>
                        <tbody>
                          {filteredMembers.map((m) => (
                            <tr key={m.memberId}>
                              <td>
                                <div className="team-person">
                                  <span className={`team-avatar team-avatar--${m.role}`} aria-hidden="true">
                                    {memberInitials(m.displayName)}
                                  </span>
                                  <span className="team-person__name">
                                    <span>{m.displayName}</span>
                                    {m.userId === session.userId ? <span className="team-you-tag">You</span> : null}
                                  </span>
                                </div>
                              </td>
                              <td>
                                <span className="team-email">{m.email}</span>
                              </td>
                              <td>
                                <span className="team-role-text">{TEAM_ROLE_LABELS[m.role]}</span>
                              </td>
                              <td>
                                <StatusDotText
                                  tone={m.isActive ? 'active' : 'expired'}
                                  label={m.isActive ? 'Active' : 'Inactive'}
                                />
                              </td>
                              <td>
                                <span className="team-date">{formatDate(m.joinedAt)}</span>
                              </td>
                              {canManage ? <td className="team-table__actions">{renderMemberActions(m)}</td> : null}
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  )}
                </div>
              </section>

              {/* Section 2: Tracked invitations (pending, accepted, expired, revoked) */}
              <section
                id="team-invitations-section"
                className="team-section-card"
                aria-labelledby="team-invitations-heading"
                data-testid="team-invitations-panel"
              >
                <div className="team-section-card__head">
                  <div>
                    <h2 id="team-invitations-heading" className="team-section-card__title">
                      Invitations
                    </h2>
                    <p className="team-section-card__subtitle">
                      Review open 7-day invitations alongside accepted, expired and revoked history.
                    </p>
                  </div>
                  <span className="team-section-card__aside">
                    {String(pendingInvitationsCount)} pending · {pluralise(invitations.length, 'invitation')} total
                  </span>
                </div>

                <div className="team-section-card__body">
                  <div className="team-filter-bar" role="group" aria-label="Filter invitations by status">
                    {(
                      [
                        ['all', `All (${String(invitations.length)})`],
                        ...TEAM_INVITATION_STATUSES.map(
                          (st): readonly [InvitationFilter, string] => [
                            st,
                            `${TEAM_INVITATION_STATUS_LABELS[st]} (${String(invitations.filter((i: TeamInvitation) => i.status === st).length)})`,
                          ],
                        ),
                      ] satisfies readonly (readonly [InvitationFilter, string])[]
                    ).map(([value, label]) => (
                      <button
                        key={value}
                        type="button"
                        className={`team-filter-btn ${inviteFilter === value ? 'team-filter-btn--active' : ''}`}
                        aria-pressed={inviteFilter === value}
                        onClick={() => {
                          setInviteFilter(value);
                        }}
                      >
                        {label}
                      </button>
                    ))}
                  </div>

                  {filteredInvitations.length === 0 ? (
                    <EmptyState
                      icon="inbox"
                      title={
                        invitations.length === 0
                          ? 'No invitations yet'
                          : `No ${
                              inviteFilter === 'all'
                                ? 'matching'
                                : TEAM_INVITATION_STATUS_LABELS[inviteFilter].toLowerCase()
                            } invitations`
                      }
                      detail={
                        <p>
                          {invitations.length === 0
                            ? 'Sent invitations appear here with their 7-day expiry window and current status.'
                            : 'No invitations match this filter. Switch filters above to view invitations in other states.'}
                        </p>
                      }
                    />
                  ) : useCards ? (
                    <div className="team-card-grid">
                      {filteredInvitations.map((inv) => (
                        <article key={inv.invitationId} className="team-card">
                          <div className="team-card__meta-strip">
                            <StatusDotText
                              tone={inv.status}
                              label={TEAM_INVITATION_STATUS_LABELS[inv.status]}
                            />
                            <span className="team-card__role-label">{TEAM_ROLE_LABELS[inv.role]}</span>
                          </div>

                          <div className="team-card__invite-main">
                            <span className="team-email team-email--strong">{inv.email}</span>
                            <span className="team-subline">Invitation sent · By {inv.invitedByName}</span>
                          </div>

                          <dl className="team-card__dl">
                            <div>
                              <dt>Assigned role</dt>
                              <dd>{TEAM_ROLE_LABELS[inv.role]}</dd>
                            </div>
                            <div>
                              <dt>Invitation date</dt>
                              <dd className="team-date">{formatDate(inv.createdAt)}</dd>
                            </div>
                            <div>
                              <dt>Expires / resolved</dt>
                              <dd>
                                <InvitationResolutionDate inv={inv} />
                              </dd>
                            </div>
                          </dl>

                          {canManage && inv.status === 'pending' ? (
                            <div className="team-card__foot">{renderInvitationAction(inv)}</div>
                          ) : null}
                        </article>
                      ))}
                    </div>
                  ) : (
                    <div className="team-table-wrap">
                      <table className="team-table">
                        <caption className="visually-hidden">Store team invitations and statuses</caption>
                        <thead>
                          <tr>
                            <th scope="col">Invited email</th>
                            <th scope="col">Assigned role</th>
                            <th scope="col">Invitation date</th>
                            <th scope="col">Expires / resolved</th>
                            <th scope="col">Status</th>
                            {canManage ? <th scope="col">Actions</th> : null}
                          </tr>
                        </thead>
                        <tbody>
                          {filteredInvitations.map((inv) => (
                            <tr key={inv.invitationId}>
                              <td>
                                <div className="team-member-cell">
                                  <span className="team-email team-email--strong">{inv.email}</span>
                                  <span className="team-subline">Invitation sent · By {inv.invitedByName}</span>
                                </div>
                              </td>
                              <td>
                                <span className="team-role-text">{TEAM_ROLE_LABELS[inv.role]}</span>
                              </td>
                              <td>
                                <span className="team-date">{formatDate(inv.createdAt)}</span>
                              </td>
                              <td>
                                <InvitationResolutionDate inv={inv} />
                              </td>
                              <td>
                                <StatusDotText
                                  tone={inv.status}
                                  label={TEAM_INVITATION_STATUS_LABELS[inv.status]}
                                />
                              </td>
                              {canManage ? (
                                <td className="team-table__actions">{renderInvitationAction(inv)}</td>
                              ) : null}
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  )}
                </div>
              </section>

              {/* Section 3: Roles and permissions (Read-only fixed model) */}
              <section
                id="team-roles-section"
                className="team-section-card"
                aria-labelledby="team-roles-heading"
                data-testid="team-roles-panel"
              >
                <div className="team-section-card__head">
                  <div>
                    <h2 id="team-roles-heading" className="team-section-card__title">
                      Roles and permissions
                    </h2>
                    <p className="team-section-card__subtitle">
                      These are standard role permissions for approved stores. Store restrictions may limit access.
                    </p>
                  </div>
                  <span className="team-section-card__aside">Read-only role reference</span>
                </div>

                <div className="team-section-card__body team-roles-body">
                  <div className="team-role-cards">
                    {STORE_STAFF_ROLES.map((r) => {
                      const info = TEAM_ROLE_SUMMARIES[r];
                      return (
                        <article key={r} className="team-role-card">
                          <div className="team-role-card__head">
                            <h3 className="team-role-card__title">{info.label}</h3>
                            <span className="team-role-card__tagline">{info.shortTagline}</span>
                          </div>
                          <p className="team-role-card__summary">{info.summary}</p>
                          <p className="team-role-card__rule">{info.assignmentRule}</p>
                        </article>
                      );
                    })}
                  </div>

                  {useMatrixCards ? (
                    <div className="team-matrix-cards" aria-label="Permissions matrix">
                      {TEAM_PERMISSION_MATRIX.map((row) => (
                        <article key={row.capability} className="team-matrix-card">
                          <h3 className="team-matrix-card__title">{row.area}</h3>
                          <p className="team-matrix-card__desc">{row.description}</p>
                          <dl className="team-matrix-card__roles">
                            {STORE_STAFF_ROLES.map((r) => {
                              const allowed = roleAllowsMatrixRow(row, r);
                              return (
                                <div key={r}>
                                  <dt>{TEAM_ROLE_LABELS[r]}</dt>
                                  <dd>
                                    {allowed ? (
                                      <span className="team-matrix-yes">
                                        <Icon name="check" size={14} /> Included
                                      </span>
                                    ) : (
                                      <span className="team-matrix-no">—</span>
                                    )}
                                  </dd>
                                </div>
                              );
                            })}
                          </dl>
                        </article>
                      ))}
                    </div>
                  ) : (
                    <div className="team-table-wrap">
                      <table className="team-matrix-table">
                        <caption className="visually-hidden">Permissions by store role</caption>
                        <thead>
                          <tr>
                            <th scope="col">Permission area</th>
                            <th scope="col" className="team-matrix-col">
                              Owner
                            </th>
                            <th scope="col" className="team-matrix-col">
                              Manager
                            </th>
                            <th scope="col" className="team-matrix-col">
                              Staff
                            </th>
                          </tr>
                        </thead>
                        <tbody>
                          {TEAM_PERMISSION_MATRIX.map((row) => (
                            <tr key={row.capability}>
                              <th scope="row" className="team-matrix-area">
                                <span className="team-matrix-area__name">{row.area}</span>
                                <span className="team-matrix-area__desc">{row.description}</span>
                              </th>
                              {STORE_STAFF_ROLES.map((r) => {
                                const allowed = roleAllowsMatrixRow(row, r);
                                return (
                                  <td key={r} className="team-matrix-cell">
                                    {allowed ? (
                                      <>
                                        <Icon name="check" size={16} className="team-check-yes" />
                                        <span className="visually-hidden">Included</span>
                                      </>
                                    ) : (
                                      <>
                                        <span className="team-check-no" aria-hidden="true">
                                          —
                                        </span>
                                        <span className="visually-hidden">Not included</span>
                                      </>
                                    )}
                                  </td>
                                );
                              })}
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  )}
                </div>
              </section>

              {/* Section 4: Recent team activity */}
              <section
                id="team-activity-section"
                className="team-section-card"
                aria-labelledby="team-activity-heading"
                data-testid="team-audit-panel"
              >
                <div className="team-section-card__head">
                  <div>
                    <h2 id="team-activity-heading" className="team-section-card__title">
                      Recent team activity
                    </h2>
                    <p className="team-section-card__subtitle">
                      Chronological record of invitations, role updates and access revocations.
                    </p>
                  </div>
                  <span className="team-section-card__aside team-audit-aside">
                    <Icon name="clock" size={14} />
                    <span>Audit log</span>
                  </span>
                </div>

                <div className="team-section-card__body">
                  {auditLog.length === 0 ? (
                    <p className="team-muted">No team role or invitation changes recorded yet.</p>
                  ) : (
                    <ol className="team-audit-list">
                      {auditLog.map((entry) => {
                        const meta = AUDIT_META[entry.action];
                        return (
                          <li key={entry.auditId} className="team-audit-item">
                            <div className="team-audit-item__top">
                              <StatusDotText tone={meta.tone} label={meta.label} />
                              <span className="team-audit-item__meta team-date">{formatDateTime(entry.createdAt)}</span>
                            </div>
                            <p className="team-audit-item__summary">{entry.summary}</p>
                            <span className="team-audit-item__meta">Recorded by {entry.actorName}</span>
                          </li>
                        );
                      })}
                    </ol>
                  )}
                </div>
              </section>
            </>
          )}
        </div>
      ) : null}

      {canManage && inviteOpen ? (
        <InviteMemberModal
          key={`invite-${membership.storeId}`}
          storeId={membership.storeId}
          storeName={snapshot.storeName}
          teamRevision={snapshot.teamRevision}
          onClose={() => {
            setInviteOpen(false);
          }}
          onCreated={(result) => {
            setOneTimeInvite(result);
            setFeedback({
              tone: 'success',
              message: `Created ${TEAM_ROLE_LABELS[result.invitation.role]} invitation for ${result.invitation.email}.`,
            });
          }}
        />
      ) : null}

      {canManage && roleTarget !== null ? (
        <RoleChangeModal
          key={`role-${membership.storeId}-${roleTarget.memberId}`}
          storeId={membership.storeId}
          member={roleTarget.fallback}
          liveMember={liveRoleMember}
          currentUserId={session.userId}
          teamRevision={snapshot.teamRevision}
          onClose={() => {
            setRoleTarget(null);
          }}
          onSuccess={(message) => {
            setFeedback({ tone: 'success', message });
          }}
        />
      ) : null}

      {canManage && removeTarget !== null ? (
        <RevokeMemberModal
          key={`remove-${membership.storeId}-${removeTarget.memberId}`}
          storeId={membership.storeId}
          storeName={snapshot.storeName}
          member={removeTarget.fallback}
          liveMember={liveRemoveMember}
          currentUserId={session.userId}
          teamRevision={snapshot.teamRevision}
          onClose={() => {
            setRemoveTarget(null);
          }}
          onSuccess={(message) => {
            setFeedback({ tone: 'success', message });
          }}
        />
      ) : null}
    </div>
  );
}
