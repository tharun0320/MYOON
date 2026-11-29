/**
 * SYNTHETIC FIXTURE DATA — development only.
 *
 * Every store, product and order here is invented for the seller portal
 * preview. Store ids use the `devfx-` prefix and `isDemo: true`, matching the
 * Customer App fixture convention. There are no customer names, phone numbers
 * or delivery addresses anywhere in this file, by design.
 */
import type { StoreStaffRole, StoreStatus } from '@myoon/contracts';

export interface FixtureStore {
  id: string;
  name: string;
  status: StoreStatus;
  address: string;
  isVerified: boolean;
  locationVerified: boolean;
  todayHours: string | null;
  isOpenNow: boolean;
  exceptionNote: string | null;
}

export const FIXTURE_STORES: readonly FixtureStore[] = [
  {
    id: 'devfx-indigo-loom',
    name: 'Indigo Loom Studio',
    status: 'approved',
    address: 'Fixture address: 14 Sample Street, Test Nagar, Chennai',
    isVerified: true,
    locationVerified: true,
    todayHours: '10:30 – 21:00',
    isOpenNow: true,
    exceptionNote: null,
  },
  {
    id: 'devfx-kora-threads',
    name: 'Kora Threads',
    status: 'approved',
    address: 'Fixture address: 3 Placeholder Road, Demo Colony, Chennai',
    isVerified: true,
    locationVerified: false,
    todayHours: null,
    isOpenNow: false,
    exceptionNote: 'Closed today for stock-taking',
  },
  {
    id: 'devfx-sutra-lane',
    name: 'Sutra Lane',
    status: 'pending',
    address: 'Fixture address: 22 Example Avenue, Sample Park, Chennai',
    isVerified: false,
    locationVerified: false,
    todayHours: '11:00 – 20:00',
    isOpenNow: false,
    exceptionNote: null,
  },
  {
    id: 'devfx-mira-handloom',
    name: 'Mira Handloom',
    status: 'suspended',
    address: 'Fixture address: 9 Demo Street, Placeholder Town, Chennai',
    isVerified: true,
    locationVerified: true,
    todayHours: '10:00 – 19:00',
    isOpenNow: false,
    exceptionNote: null,
  },
  {
    // Created by the approval of an application (S1B-4B-2). Its own store status starts at pending.
    id: 'devfx-kalam-craft-house',
    name: 'Kalam Craft House',
    status: 'pending',
    address: 'Fixture address: 9 Sample Lane, Test Park, Chennai',
    isVerified: false,
    locationVerified: false,
    todayHours: null,
    isOpenNow: false,
    exceptionNote: null,
  },
];

export interface FixturePersona {
  id: string;
  userId: string;
  displayLabel: string;
  /** Synthetic name recorded as the actor in audit entries. */
  displayName: string;
  label: string;
  description: string;
  memberships: readonly { storeId: string; role: StoreStaffRole; joinedDaysAgo: number }[];
}

export const FIXTURE_PERSONAS: readonly FixturePersona[] = [
  {
    id: 'owner-multi',
    userId: '00000000-0000-4000-8000-00000000f001',
    displayLabel: 'owner@fixture.invalid',
    displayName: 'Fixture Owner',
    label: 'Owner of several stores',
    description: 'Owner of Indigo Loom Studio, Sutra Lane (pending) and Mira Handloom (suspended); manager at Kora Threads.',
    memberships: [
      { storeId: 'devfx-indigo-loom', role: 'owner', joinedDaysAgo: 210 },
      { storeId: 'devfx-kora-threads', role: 'manager', joinedDaysAgo: 95 },
      { storeId: 'devfx-sutra-lane', role: 'owner', joinedDaysAgo: 4 },
      { storeId: 'devfx-mira-handloom', role: 'owner', joinedDaysAgo: 400 },
    ],
  },
  {
    id: 'staff-single',
    userId: '00000000-0000-4000-8000-00000000f002',
    displayLabel: 'staff@fixture.invalid',
    displayName: 'Fixture Staff',
    label: 'Counter staff',
    description: 'Staff at Indigo Loom Studio only. Cannot see revenue or manage the team.',
    memberships: [{ storeId: 'devfx-indigo-loom', role: 'staff', joinedDaysAgo: 30 }],
  },
  {
    id: 'applicant',
    userId: '00000000-0000-4000-8000-00000000f003',
    displayLabel: 'applicant@fixture.invalid',
    displayName: 'Fixture Applicant',
    label: 'Applicant awaiting review',
    description: 'Submitted a seller application (Fixture Weaves). No store yet.',
    memberships: [],
  },
  {
    id: 'newcomer',
    userId: '00000000-0000-4000-8000-00000000f004',
    displayLabel: 'newcomer@fixture.invalid',
    displayName: 'Fixture Newcomer',
    label: 'New account, no application',
    description: 'Signed in but has not applied to sell yet.',
    memberships: [],
  },
  {
    id: 'applicant-draft',
    userId: '00000000-0000-4000-8000-00000000f006',
    displayLabel: 'draft.applicant@fixture.invalid',
    displayName: 'Fixture Draft Applicant',
    label: 'Applicant with a saved draft',
    description: 'Started an application and saved it as a draft. No store yet.',
    memberships: [],
  },
  {
    id: 'applicant-changes',
    userId: '00000000-0000-4000-8000-00000000f007',
    displayLabel: 'changes.applicant@fixture.invalid',
    displayName: 'Fixture Changes Applicant',
    label: 'Applicant asked for changes',
    description: 'The MYOON reviewer asked for corrections to the application.',
    memberships: [],
  },
  {
    id: 'applicant-rejected',
    userId: '00000000-0000-4000-8000-00000000f008',
    displayLabel: 'rejected.applicant@fixture.invalid',
    displayName: 'Fixture Rejected Applicant',
    label: 'Applicant not approved',
    description: 'The application was not approved. A new one can be started.',
    memberships: [],
  },
  {
    id: 'approved-owner',
    userId: '00000000-0000-4000-8000-00000000f005',
    displayLabel: 'approved.owner@fixture.invalid',
    displayName: 'Fixture Approved Owner',
    label: 'Newly approved boutique owner',
    description: 'Application approved; owner of Kalam Craft House, which is awaiting go-live.',
    memberships: [{ storeId: 'devfx-kalam-craft-house', role: 'owner', joinedDaysAgo: 1 }],
  },
];

// Orders live in orders-seed.ts (Stage S1B-3), shared by the order screens and the dashboard.


/** Range covered by the fixture dashboard summary. */
export const FIXTURE_RANGE_DAYS = 7;
