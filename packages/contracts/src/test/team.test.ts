import { describe, expect, it } from 'vitest';
import {
  DEFAULT_INVITATION_TTL_DAYS,
  InviteableTeamRoleSchema,
  SELLER_RPC_CATALOG,
  SellerTeamRpc,
  TeamInvitationSchema,
  TeamInviteEmailSchema,
  TeamInviteTokenSchema,
  normalizeTeamEmail,
  rpcStage,
  sha256Hex,
} from '../index';

describe('team management domain & RPC contracts (Stage S1B-4B-1)', () => {
  it('computes standard SHA-256 digests for invitation token hashing', () => {
    expect(sha256Hex('')).toBe('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    expect(sha256Hex('abc')).toBe('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  });

  it('normalizes email addresses cleanly', () => {
    expect(normalizeTeamEmail('  Asha.Manager@Fixture.Invalid  ')).toBe('asha.manager@fixture.invalid');
    expect(TeamInviteEmailSchema.parse('  New.Staff@Fixture.Invalid ')).toBe('new.staff@fixture.invalid');
  });

  it('permits inviting manager and staff only, rejecting owner invites and role promotions', () => {
    expect(InviteableTeamRoleSchema.safeParse('manager').success).toBe(true);
    expect(InviteableTeamRoleSchema.safeParse('staff').success).toBe(true);
    expect(InviteableTeamRoleSchema.safeParse('owner').success).toBe(false);

    expect(
      SellerTeamRpc.seller_staff_invite.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_email: 'escalate@fixture.invalid',
        p_role: 'owner',
        p_expected_revision: 1,
        p_request_id: '00000000-0000-4000-8000-000000000010',
      }).success,
    ).toBe(false);

    expect(
      SellerTeamRpc.seller_staff_set_role.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_member_id: '00000000-0000-4000-8000-000000000099',
        p_new_role: 'owner',
        p_expected_revision: 1,
        p_request_id: '00000000-0000-4000-8000-000000000011',
      }).success,
    ).toBe(false);
  });

  it('enforces high-entropy invite token shape and 7-day default TTL', () => {
    expect(DEFAULT_INVITATION_TTL_DAYS).toBe(7);
    expect(TeamInviteTokenSchema.safeParse('short').success).toBe(false);
    expect(TeamInviteTokenSchema.safeParse('myoon_inv_1234567890abcdef123456').success).toBe(true);
  });

  it('excludes raw token, tokenPreviewHint, and tokenHash from TeamInvitation list schema', () => {
    const shapeKeys = Object.keys(TeamInvitationSchema.shape);
    expect(shapeKeys).not.toContain('token');
    expect(shapeKeys).not.toContain('tokenHash');
    expect(shapeKeys).not.toContain('tokenPreviewHint');
  });

  it('marks all Proposal 025 team RPCs accurately as proposed_s0 in catalog', () => {
    const teamRpcs = [
      'seller_staff_list',
      'seller_staff_invite',
      'seller_staff_invite_revoke',
      'seller_staff_accept_invite',
      'seller_staff_set_role',
      'seller_staff_remove',
    ] as const;

    expect(Object.keys(SellerTeamRpc)).toEqual([...teamRpcs]);

    for (const rpcName of teamRpcs) {
      expect(rpcStage(rpcName)).toBe('proposed_s0');
      const entry = SELLER_RPC_CATALOG.find((item) => item.name === rpcName);
      expect(entry?.source).toContain('Proposal 025');
    }
  });
});
