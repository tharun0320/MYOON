import {
  roleHasCapabilityHint,
  type InviteableTeamRole,
  type SellerCapability,
  type StoreStaffRole,
} from '@myoon/contracts';

export interface TeamRoleSummary {
  readonly role: StoreStaffRole;
  readonly label: string;
  readonly shortTagline: string;
  readonly summary: string;
  readonly assignmentRule: string;
}

export const TEAM_ROLE_SUMMARIES: Readonly<Record<StoreStaffRole, TeamRoleSummary>> = {
  owner: {
    role: 'owner',
    label: 'Owner',
    shortTagline: 'Full store & team administration',
    summary:
      'Complete access across orders, catalog, inventory, pricing, sales revenue, store settings, business/tax proposals and team management.',
    assignmentRule:
      'Existing store owners are protected against role changes or removal. Ownership transfer is unavailable in this release.',
  },
  manager: {
    role: 'manager',
    label: 'Manager',
    shortTagline: 'Operations, catalog, pricing & store hours',
    summary:
      'Manages day-to-day store operations including orders and cancellations, product catalog, inventory stock, pricing, store profile/hours and sales reporting, with read-only team directory access.',
    assignmentRule:
      'Cannot submit legal business, delivery or GST/PAN proposals and cannot invite, edit or remove team members.',
  },
  staff: {
    role: 'staff',
    label: 'Staff',
    shortTagline: 'Order fulfilment & stock updates only',
    summary:
      'Focused counter and packing access to view/advance approved-store orders and adjust SKU stock counts.',
    assignmentRule:
      'Cannot view sales revenue, handle cancellations, edit products or pricing, open store settings or view team management.',
  },
};

export interface TeamPermissionMatrixRow {
  readonly capability: SellerCapability;
  readonly area: string;
  readonly description: string;
  readonly owner: boolean;
  readonly manager: boolean;
  readonly staff: boolean;
}

const CAPABILITY_ROWS: readonly Readonly<{
  capability: SellerCapability;
  area: string;
  description: string;
}>[] = [
  {
    capability: 'dashboard.view_revenue',
    area: 'Store overview & sales figures',
    description: 'View delivered sales revenue, sales charts and revenue metrics (staff see operational counts only).',
  },
  {
    capability: 'orders.view_and_advance',
    area: 'Order fulfilment',
    description: 'View customer orders and advance packing and dispatch statuses once the store is approved.',
  },
  {
    capability: 'orders.cancel_and_review',
    area: 'Order cancellations & review',
    description: 'Review cancellation requests and resolve order exceptions.',
  },
  {
    capability: 'catalog.manage',
    area: 'Products & catalog',
    description: 'Create, edit and submit products, variants, HSN details and imagery.',
  },
  {
    capability: 'stock.adjust',
    area: 'Inventory stock adjustments',
    description: 'Update available stock counts across store SKUs and view stock adjustment history.',
  },
  {
    capability: 'offers.price_and_activation',
    area: 'Pricing & listing availability',
    description: 'Update selling price, MRP discounts and active listing availability.',
  },
  {
    capability: 'store.edit_profile_hours',
    area: 'Store profile, contact & hours',
    description: 'Update storefront description, contact details, location, opening hours and holiday closures.',
  },
  {
    capability: 'store.propose_delivery_tax',
    area: 'Business, delivery & tax proposals',
    description: 'Submit legal business name, GSTIN/PAN or delivery/payout updates for MYOON verification.',
  },
  {
    capability: 'team.view',
    area: 'Team directory (read-only)',
    description: 'Open Team management to inspect current members, roles and invitation history.',
  },
  {
    capability: 'team.manage',
    area: 'Team administration',
    description: 'Invite teammates, change Staff/Manager roles, revoke invitations and remove team members.',
  },
];

export const TEAM_PERMISSION_MATRIX: readonly TeamPermissionMatrixRow[] = CAPABILITY_ROWS.map((item) => ({
  capability: item.capability,
  area: item.area,
  description: item.description,
  owner: roleHasCapabilityHint('owner', item.capability, 'approved'),
  manager: roleHasCapabilityHint('manager', item.capability, 'approved'),
  staff: roleHasCapabilityHint('staff', item.capability, 'approved'),
}));

export function roleAllowsMatrixRow(row: TeamPermissionMatrixRow, role: StoreStaffRole): boolean {
  if (role === 'owner') return row.owner;
  if (role === 'manager') return row.manager;
  return row.staff;
}

export interface InviteRoleDetails {
  readonly role: InviteableTeamRole;
  readonly label: string;
  readonly summary: string;
  readonly grantedAreas: readonly string[];
  readonly restrictedAreas: readonly string[];
}

export function getInviteRoleDetails(role: InviteableTeamRole): InviteRoleDetails {
  const roleSummary = TEAM_ROLE_SUMMARIES[role];
  const grantedAreas = TEAM_PERMISSION_MATRIX.filter((row) => roleAllowsMatrixRow(row, role)).map((row) => row.area);
  const restrictedAreas = TEAM_PERMISSION_MATRIX.filter((row) => !roleAllowsMatrixRow(row, role)).map(
    (row) => row.area,
  );
  return {
    role,
    label: roleSummary.label,
    summary: roleSummary.summary,
    grantedAreas,
    restrictedAreas,
  };
}

export interface RolePermissionDiff {
  readonly gained: readonly TeamPermissionMatrixRow[];
  readonly removed: readonly TeamPermissionMatrixRow[];
  readonly unchangedCount: number;
}

export function describeRolePermissionDiff(
  currentRole: StoreStaffRole,
  proposedRole: InviteableTeamRole,
): RolePermissionDiff {
  const gained: TeamPermissionMatrixRow[] = [];
  const removed: TeamPermissionMatrixRow[] = [];
  let unchangedCount = 0;

  for (const row of TEAM_PERMISSION_MATRIX) {
    const had = roleAllowsMatrixRow(row, currentRole);
    const willHave = roleAllowsMatrixRow(row, proposedRole);
    if (!had && willHave) gained.push(row);
    else if (had && !willHave) removed.push(row);
    else if (had && willHave) unchangedCount += 1;
  }

  return { gained, removed, unchangedCount };
}
