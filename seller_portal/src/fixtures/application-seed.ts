/**
 * SYNTHETIC SELLER APPLICATIONS — development only (Stage S1B-4B-2).
 *
 * Every applicant, boutique, address, GSTIN and phone number here is invented.
 * Emails use the reserved `.invalid` domain. Phone numbers are `+1000…` placeholders,
 * never Indian mobile numbers. GSTINs follow the format only and belong to nobody.
 */
import { EMPTY_APPLICATION_CONTENT, type ApplicationContent, type ApplicationStatus, type ReviewerFeedback } from '@myoon/contracts';

export interface ApplicationSeed {
  seq: number;
  applicantUserId: string;
  status: ApplicationStatus;
  content: ApplicationContent;
  createdDaysAgo: number;
  submittedDaysAgo: number | null;
  decidedDaysAgo: number | null;
  feedback: Omit<ReviewerFeedback, 'decidedAt'> | null;
  resultingStoreId: string | null;
}

const COMPLETE_BASE: ApplicationContent = {
  ...EMPTY_APPLICATION_CONTENT,
  categoryLabel: 'Handloom sarees',
  fashionGroups: ['womenswear'],
  description: 'Handwoven cotton and silk sarees from a small family workshop, finished by hand.',
  addressLine1: '1 Sample Street, Test Nagar',
  city: 'Chennai',
  stateCode: '33',
  postalCode: '600001',
  businessType: 'sole_proprietorship',
  taxpayerType: 'regular',
  logoTone: 2,
  coverTone: 4,
  declarationAccepted: true,
};

export const APPLICATION_SEED: readonly ApplicationSeed[] = [
  {
    seq: 1,
    applicantUserId: '00000000-0000-4000-8000-00000000f003',
    status: 'submitted',
    content: {
      ...COMPLETE_BASE,
      storeName: 'Fixture Weaves',
      contactName: 'Fixture Applicant',
      contactEmail: 'applicant@fixture.invalid',
      contactPhone: '+10000000003',
      legalName: 'Fixture Weaves',
      gstin: '33FIXWV1234F1ZI',
    },
    createdDaysAgo: 5,
    submittedDaysAgo: 2,
    decidedDaysAgo: null,
    feedback: null,
    resultingStoreId: null,
  },
  {
    seq: 2,
    applicantUserId: '00000000-0000-4000-8000-00000000f006',
    status: 'draft',
    content: {
      ...EMPTY_APPLICATION_CONTENT,
      storeName: 'Thread and Loom Atelier',
      categoryLabel: 'Embroidered kurtas',
      fashionGroups: ['womenswear', 'menswear'],
      description: 'Hand-embroidered kurtas made to order.',
      contactName: 'Fixture Draft Applicant',
      contactEmail: 'draft.applicant@fixture.invalid',
    },
    createdDaysAgo: 1,
    submittedDaysAgo: null,
    decidedDaysAgo: null,
    feedback: null,
    resultingStoreId: null,
  },
  {
    seq: 3,
    applicantUserId: '00000000-0000-4000-8000-00000000f007',
    status: 'changes_requested',
    content: {
      ...COMPLETE_BASE,
      storeName: 'Saffron Stitch',
      categoryLabel: 'Bridal blouses',
      contactName: 'Fixture Changes Applicant',
      contactEmail: 'changes.applicant@fixture.invalid',
      contactPhone: '+10000000007',
      addressLine1: 'Sample Road',
      legalName: 'Saffron Stitch',
      gstin: '33SAFFS1234S1ZF',
    },
    createdDaysAgo: 6,
    submittedDaysAgo: 4,
    decidedDaysAgo: 1,
    feedback: {
      decision: 'changes_requested',
      message: 'Thanks for applying. Two details need correcting before we can continue the review.',
      fieldIssues: [
        { field: 'addressLine1', message: 'Add the shop or building number so the delivery partner can find the boutique.' },
        { field: 'legalName', message: 'Use the legal name exactly as it appears on your GST registration.' },
      ],
    },
    resultingStoreId: null,
  },
  {
    seq: 4,
    applicantUserId: '00000000-0000-4000-8000-00000000f008',
    status: 'rejected',
    content: {
      ...COMPLETE_BASE,
      storeName: 'Northern Drape Co',
      contactName: 'Fixture Rejected Applicant',
      contactEmail: 'rejected.applicant@fixture.invalid',
      contactPhone: '+10000000008',
      city: 'Fixture City',
      stateCode: '07',
      postalCode: '110001',
      legalName: 'Northern Drape Co',
      gstin: '07NORTH1234N1Z2',
    },
    createdDaysAgo: 10,
    submittedDaysAgo: 8,
    decidedDaysAgo: 3,
    feedback: {
      decision: 'rejected',
      message: 'MYOON is onboarding boutiques in Chennai first. Your boutique is outside the launch area, so we cannot approve it yet.',
      fieldIssues: [],
    },
    resultingStoreId: null,
  },
  {
    seq: 5,
    applicantUserId: '00000000-0000-4000-8000-00000000f005',
    status: 'approved',
    content: {
      ...COMPLETE_BASE,
      storeName: 'Kalam Craft House',
      categoryLabel: 'Kalamkari and block prints',
      fashionGroups: ['womenswear', 'accessories'],
      description: 'Hand-painted kalamkari dupattas and block-printed stoles from a family workshop.',
      contactName: 'Fixture Approved Owner',
      contactEmail: 'approved.owner@fixture.invalid',
      contactPhone: '+10000000005',
      addressLine1: '9 Sample Lane, Test Park',
      postalCode: '600002',
      legalName: 'Kalam Craft House',
      gstin: '33KALAM1234K1ZD',
    },
    createdDaysAgo: 9,
    submittedDaysAgo: 7,
    decidedDaysAgo: 1,
    feedback: {
      decision: 'approved',
      message: 'Welcome to MYOON. Your store has been created. Add your hours and products while we verify your GSTIN and location.',
      fieldIssues: [],
    },
    resultingStoreId: 'devfx-kalam-craft-house',
  },
];
