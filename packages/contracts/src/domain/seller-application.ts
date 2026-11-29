/**
 * Seller application (onboarding) contracts — Stage S1B-4B-2.
 *
 * Status of everything in this file: PROPOSED (S0 §7.2, Proposal 025). There is no
 * `seller_applications` table and no application RPC in any SQL file.
 *
 * Field limits follow DEPLOYED SQL where the value later lands in it:
 * - `public.stores` (20261104060738_home_catalog.sql): name 1–120, category_label ≤ 80,
 *   fashion_groups (values of `categories.fashion_group`), address ≤ 240, description ≤ 2000.
 * - `public.store_tax_profiles` (20261109122703_checkout_quotes.sql): legal_name 1–200,
 *   trade_name ≤ 200, gstin pattern, seller_state_code 2 digits, taxpayer_type.
 * Contact email and phone reuse the PROPOSED Proposal 026 store contact schemas.
 *
 * Application status is NOT store status. Approval creates a store whose own status starts
 * at `pending` (S0 §5 row 2); the application then stays `approved`.
 */
import { z } from 'zod';
import { ApplicationIdSchema, StoreIdSchema, TimestampSchema } from './ids';
import { ContactEmailSchema, StoreHourSchema, isValidContactPhone } from './store-management';

/* ------------------------------------------------------------------ */
/* Status                                                              */
/* ------------------------------------------------------------------ */

/** Same enum as `SellerContextSchema.application.status` (S0 Proposal 025). */
export const APPLICATION_STATUSES = ['draft', 'submitted', 'changes_requested', 'approved', 'rejected', 'withdrawn'] as const;
export const ApplicationStatusSchema = z.enum(APPLICATION_STATUSES);
export type ApplicationStatus = z.infer<typeof ApplicationStatusSchema>;

/** At most one application per applicant may be in one of these (S0: "unique live application"). */
export const LIVE_APPLICATION_STATUSES = ['draft', 'submitted', 'changes_requested'] as const satisfies readonly ApplicationStatus[];
/** The applicant may edit content only in these. */
export const EDITABLE_APPLICATION_STATUSES = ['draft', 'changes_requested'] as const satisfies readonly ApplicationStatus[];
/** Terminal: no change of any kind. */
export const FINAL_APPLICATION_STATUSES = ['approved', 'rejected', 'withdrawn'] as const satisfies readonly ApplicationStatus[];

export function isLiveApplication(status: ApplicationStatus): boolean {
  return (LIVE_APPLICATION_STATUSES as readonly ApplicationStatus[]).includes(status);
}
export function isEditableApplication(status: ApplicationStatus): boolean {
  return (EDITABLE_APPLICATION_STATUSES as readonly ApplicationStatus[]).includes(status);
}

/* ------------------------------------------------------------------ */
/* Value sets from deployed SQL                                        */
/* ------------------------------------------------------------------ */

/** `categories.fashion_group` values a store can list under (`all` is a browse filter only). */
export const STORE_FASHION_GROUPS = ['womenswear', 'menswear', 'streetwear', 'footwear', 'luxury', 'accessories'] as const;
export const StoreFashionGroupSchema = z.enum(STORE_FASHION_GROUPS);
export type StoreFashionGroup = z.infer<typeof StoreFashionGroupSchema>;

/** `store_tax_profiles.taxpayer_type` check constraint. */
export const TAXPAYER_TYPES = ['regular', 'composition', 'unregistered', 'sez'] as const;
export const TaxpayerTypeSchema = z.enum(TAXPAYER_TYPES);
export type TaxpayerType = z.infer<typeof TaxpayerTypeSchema>;

/** `store_tax_profiles.gstin` check constraint, copied exactly. */
export const GSTIN_PATTERN = /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$/;

const GSTIN_ALPHABET = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

/**
 * The 15th GSTIN character, computed exactly as the DEPLOYED
 * `checkout_private.validate_gstin` does (20261109122703_checkout_quotes.sql): for characters
 * 1–14, value × (1 for odd positions, 2 for even), sum of quotient and remainder by 36,
 * check = (36 − sum mod 36) mod 36.
 */
export function gstinCheckCharacter(first14: string): string | null {
  if (first14.length !== 14) return null;
  let sum = 0;
  for (let i = 0; i < 14; i += 1) {
    const codePoint = GSTIN_ALPHABET.indexOf(first14.charAt(i));
    if (codePoint < 0) return null;
    const product = codePoint * (i % 2 === 0 ? 1 : 2);
    sum += Math.floor(product / 36) + (product % 36);
  }
  return GSTIN_ALPHABET.charAt((36 - (sum % 36)) % 36);
}

/** Same answer as `checkout_private.validate_gstin`: pattern and check digit. Says nothing about registration. */
export function isFormatValidGstin(value: string): boolean {
  const gstin = value.trim().toUpperCase();
  return GSTIN_PATTERN.test(gstin) && gstinCheckCharacter(gstin.slice(0, 14)) === gstin.charAt(14);
}

/** PIN code check used by the Orders proposals (`postal_code ~ '^[1-9][0-9]{5}$'`). */
export const POSTAL_CODE_PATTERN = /^[1-9][0-9]{5}$/;

/** DEPLOYED `public.stores.address` check: `char_length(address) <= 240`. */
export const STORE_ADDRESS_MAX = 240;

/**
 * GST state codes (first two digits of a GSTIN; `store_tax_profiles.seller_state_code`).
 * The address state is chosen from this list so the two always agree.
 */
export const GST_STATES = [
  { code: '01', name: 'Jammu and Kashmir' },
  { code: '02', name: 'Himachal Pradesh' },
  { code: '03', name: 'Punjab' },
  { code: '04', name: 'Chandigarh' },
  { code: '05', name: 'Uttarakhand' },
  { code: '06', name: 'Haryana' },
  { code: '07', name: 'Delhi' },
  { code: '08', name: 'Rajasthan' },
  { code: '09', name: 'Uttar Pradesh' },
  { code: '10', name: 'Bihar' },
  { code: '11', name: 'Sikkim' },
  { code: '12', name: 'Arunachal Pradesh' },
  { code: '13', name: 'Nagaland' },
  { code: '14', name: 'Manipur' },
  { code: '15', name: 'Mizoram' },
  { code: '16', name: 'Tripura' },
  { code: '17', name: 'Meghalaya' },
  { code: '18', name: 'Assam' },
  { code: '19', name: 'West Bengal' },
  { code: '20', name: 'Jharkhand' },
  { code: '21', name: 'Odisha' },
  { code: '22', name: 'Chhattisgarh' },
  { code: '23', name: 'Madhya Pradesh' },
  { code: '24', name: 'Gujarat' },
  { code: '26', name: 'Dadra and Nagar Haveli and Daman and Diu' },
  { code: '27', name: 'Maharashtra' },
  { code: '29', name: 'Karnataka' },
  { code: '30', name: 'Goa' },
  { code: '31', name: 'Lakshadweep' },
  { code: '32', name: 'Kerala' },
  { code: '33', name: 'Tamil Nadu' },
  { code: '34', name: 'Puducherry' },
  { code: '35', name: 'Andaman and Nicobar Islands' },
  { code: '36', name: 'Telangana' },
  { code: '37', name: 'Andhra Pradesh' },
  { code: '38', name: 'Ladakh' },
] as const;
export type GstStateCode = (typeof GST_STATES)[number]['code'];
const STATE_CODES = new Set<string>(GST_STATES.map((s) => s.code));

/**
 * The single string approval writes to `public.stores.address` (at most STORE_ADDRESS_MAX characters):
 * "line 1, line 2, city, State PIN" with empty parts left out.
 */
export function formatStoreAddress(parts: { addressLine1: string; addressLine2: string; city: string; stateCode: string; postalCode: string }): string {
  const state = GST_STATES.find((st) => st.code === parts.stateCode)?.name ?? '';
  const statePin = [state, parts.postalCode.trim()].filter((p) => p !== '').join(' ');
  return [parts.addressLine1.trim(), parts.addressLine2.trim(), parts.city.trim(), statePin].filter((p) => p !== '').join(', ');
}

/** PROPOSED: business constitution, not stored in deployed SQL yet. */
export const BUSINESS_TYPES = ['sole_proprietorship', 'partnership', 'llp', 'private_limited', 'other'] as const;
export const BusinessTypeSchema = z.enum(BUSINESS_TYPES);
export type BusinessType = z.infer<typeof BusinessTypeSchema>;

/** Udyam, CIN, LLPIN, shop-licence or similar reference. Format only; MYOON verifies it later. */
export const REGISTRATION_NUMBER_PATTERN = /^[A-Za-z0-9][A-Za-z0-9/-]{3,49}$/;

/**
 * Store categories for the seven-screen onboarding (Screen 3). Contract v2 (Step 03B, owner D4):
 * the 16 broad categories already shown on Screen 3, adopted as the list until an official MYOON
 * taxonomy replaces it. The same ids are checked by the database.
 */
export const STORE_CATEGORIES = [
  { id: 'fashion_apparel', label: 'Fashion and apparel' },
  { id: 'footwear', label: 'Footwear' },
  { id: 'accessories', label: 'Accessories' },
  { id: 'jewellery', label: 'Jewellery' },
  { id: 'bags_luggage', label: 'Bags and luggage' },
  { id: 'beauty_personal_care', label: 'Beauty and personal care' },
  { id: 'health_wellness', label: 'Health and wellness' },
  { id: 'electronics', label: 'Electronics' },
  { id: 'home_living', label: 'Home and living' },
  { id: 'kitchen_dining', label: 'Kitchen and dining' },
  { id: 'kids_baby', label: 'Kids and baby' },
  { id: 'toys_games', label: 'Toys and games' },
  { id: 'sports_fitness', label: 'Sports and fitness' },
  { id: 'books_stationery', label: 'Books and stationery' },
  { id: 'grocery_gourmet', label: 'Grocery and gourmet' },
  { id: 'handicrafts_art', label: 'Handicrafts and art' },
] as const;
export type StoreCategoryId = (typeof STORE_CATEGORIES)[number]['id'];
export const StoreCategoryIdSchema = z.enum(STORE_CATEGORIES.map((category) => category.id) as [StoreCategoryId, ...StoreCategoryId[]]);
export const LANDMARK_MAX = 100;

/** Synthetic placeholder artwork. No upload exists in this stage. */
export const PLACEHOLDER_TONE_COUNT = 6;

/* ------------------------------------------------------------------ */
/* Content                                                             */
/* ------------------------------------------------------------------ */

const text = (max: number) => z.string().trim().max(max);

/**
 * Everything the applicant fills in. Empty string means "not answered yet", so a draft can be
 * partial. `.strict()` refuses unknown keys: an applicant cannot send `status`, verification
 * flags, a reviewer decision or a store id through the content.
 */
export const ApplicationContentSchema = z
  .object({
    storeName: text(120),
    categoryLabel: text(80),
    fashionGroups: z.array(StoreFashionGroupSchema).max(STORE_FASHION_GROUPS.length),
    description: text(2000),
    contactName: text(100),
    contactEmail: text(254),
    contactPhone: text(30),
    addressLine1: text(200),
    addressLine2: text(200),
    city: text(100),
    stateCode: z.union([z.literal(''), z.string().refine((code) => STATE_CODES.has(code), 'Choose a state')]),
    postalCode: text(6),
    legalName: text(200),
    tradeName: text(200),
    businessType: z.union([z.literal(''), BusinessTypeSchema]),
    registrationNumber: text(50),
    taxpayerType: z.union([z.literal(''), TaxpayerTypeSchema]),
    gstin: text(15),
    logoTone: z.number().int().min(0).max(PLACEHOLDER_TONE_COUNT - 1).nullable(),
    coverTone: z.number().int().min(0).max(PLACEHOLDER_TONE_COUNT - 1).nullable(),
    declarationAccepted: z.boolean(),
    // Contract v2 (Step 03B), optional so older content and fixtures stay valid:
    storeCategories: z.array(StoreCategoryIdSchema).max(STORE_CATEGORIES.length).optional(),
    landmark: text(LANDMARK_MAX).optional(),
    /** Open intervals in the store contract's `StoreHour` shape; a day with no rows is closed. */
    weeklyHours: z.array(StoreHourSchema).max(28).optional(),
  })
  .strict();
export type ApplicationContent = z.infer<typeof ApplicationContentSchema>;
export type ApplicationField = keyof ApplicationContent;

export const EMPTY_APPLICATION_CONTENT: ApplicationContent = {
  storeName: '',
  categoryLabel: '',
  fashionGroups: [],
  description: '',
  contactName: '',
  contactEmail: '',
  contactPhone: '',
  addressLine1: '',
  addressLine2: '',
  city: '',
  stateCode: '',
  postalCode: '',
  legalName: '',
  tradeName: '',
  businessType: '',
  registrationNumber: '',
  taxpayerType: '',
  gstin: '',
  logoTone: null,
  coverTone: null,
  declarationAccepted: false,
};

/** The wizard steps and the fields each one owns. */
export const APPLICATION_STEPS = [
  { id: 'boutique', title: 'Your boutique', fields: ['storeName', 'categoryLabel', 'fashionGroups', 'description'] },
  {
    id: 'contact',
    title: 'Contact and address',
    fields: ['contactName', 'contactEmail', 'contactPhone', 'addressLine1', 'addressLine2', 'city', 'stateCode', 'postalCode'],
  },
  { id: 'business', title: 'Business and tax', fields: ['legalName', 'tradeName', 'businessType', 'registrationNumber', 'taxpayerType', 'gstin'] },
  { id: 'branding', title: 'Logo and cover', fields: ['logoTone', 'coverTone'] },
  { id: 'review', title: 'Review and submit', fields: ['declarationAccepted'] },
] as const satisfies readonly { id: string; title: string; fields: readonly ApplicationField[] }[];
export type ApplicationStepId = (typeof APPLICATION_STEPS)[number]['id'];

export function stepOfField(field: ApplicationFeedbackField): ApplicationStepId {
  const step = APPLICATION_STEPS.find((s) => (s.fields as readonly string[]).includes(field));
  return step?.id ?? 'review';
}

export const APPLICATION_FIELDS = APPLICATION_STEPS.flatMap((s) => s.fields as readonly ApplicationField[]);
export const ApplicationFieldSchema = z.enum(APPLICATION_FIELDS as [ApplicationField, ...ApplicationField[]]);

/**
 * Fields a MYOON reviewer may point at in feedback (Step 03D): every content field, including the
 * seven-screen v2 fields, plus the separately stored PAN details. Feedback never contains a PAN value
 * (the database refuses one); `maskPanLike` is a second, display-side safeguard.
 */
export const APPLICATION_FEEDBACK_FIELDS = [...APPLICATION_FIELDS, 'storeCategories', 'landmark', 'weeklyHours', 'pan', 'enrolmentId'] as const;
export type ApplicationFeedbackField = ApplicationField | 'pan' | 'enrolmentId';
export const ApplicationFeedbackFieldSchema = z.enum(APPLICATION_FEEDBACK_FIELDS as unknown as [ApplicationFeedbackField, ...ApplicationFeedbackField[]]);

/** Hides anything shaped like a PAN (and so the PAN inside a GSTIN) before text is shown. */
export function maskPanLike(text: string): string {
  return text.replace(/[A-Za-z]{5}[0-9]{4}[A-Za-z]/g, '[hidden]');
}

export const DESCRIPTION_MIN_FOR_SUBMIT = 30;

export interface ApplicationIssue {
  field: ApplicationField;
  step: ApplicationStepId;
  message: string;
}

/**
 * The rules the PROPOSED server applies. `draft`: only values that are present must be well
 * formed. `submit`: additionally every required answer, and the cross-field tax rules.
 */
export function applicationContentIssues(content: ApplicationContent, mode: 'draft' | 'submit'): ApplicationIssue[] {
  const issues: ApplicationIssue[] = [];
  const add = (field: ApplicationField, message: string) => {
    issues.push({ field, step: stepOfField(field), message });
  };
  const has = (value: string) => value.trim() !== '';

  // Format of present values (drafts and submissions).
  if (has(content.contactEmail) && !ContactEmailSchema.safeParse(content.contactEmail).success) add('contactEmail', 'Enter a valid email address.');
  if (has(content.contactPhone) && !isValidContactPhone(content.contactPhone)) add('contactPhone', 'Enter a 10-digit phone number or one with a country code.');
  if (has(content.postalCode) && !POSTAL_CODE_PATTERN.test(content.postalCode.trim())) add('postalCode', 'Enter a 6-digit PIN code.');
  if (has(content.gstin)) {
    const gstin = content.gstin.trim().toUpperCase();
    if (!GSTIN_PATTERN.test(gstin)) add('gstin', 'Enter a 15-character GSTIN, such as 33ABCDE1234F1Z7.');
    else if (!isFormatValidGstin(gstin)) add('gstin', 'The last character of this GSTIN does not match its check digit. Check it for typing mistakes.');
  }
  // A GSTIN with "not registered" contradicts itself, in a draft as much as in a submission.
  if (content.taxpayerType === 'unregistered' && has(content.gstin)) add('gstin', 'Remove the GSTIN or choose a GST-registered type.');
  const address = formatStoreAddress(content);
  if (address.length > STORE_ADDRESS_MAX) {
    add(
      has(content.addressLine2) ? 'addressLine2' : 'addressLine1',
      `The full address is ${String(address.length)} characters; a store address can have at most ${String(STORE_ADDRESS_MAX)}. Shorten the street or area.`,
    );
  }
  if (has(content.registrationNumber) && !REGISTRATION_NUMBER_PATTERN.test(content.registrationNumber.trim())) {
    add('registrationNumber', 'Use 4–50 letters, digits, "/" or "-".');
  }
  if (new Set(content.fashionGroups).size !== content.fashionGroups.length) add('fashionGroups', 'Choose each group once.');

  if (mode === 'draft') return issues;

  const required: [ApplicationField, string, string][] = [
    ['storeName', content.storeName, 'Enter your boutique name.'],
    ['categoryLabel', content.categoryLabel, 'Say what your boutique specialises in.'],
    ['description', content.description, 'Describe your boutique.'],
    ['contactName', content.contactName, 'Enter the name of the person MYOON should contact.'],
    ['contactEmail', content.contactEmail, 'Enter a contact email.'],
    ['contactPhone', content.contactPhone, 'Enter a contact phone number.'],
    ['addressLine1', content.addressLine1, 'Enter the street address of your boutique.'],
    ['city', content.city, 'Enter the city.'],
    ['stateCode', content.stateCode, 'Choose the state.'],
    ['postalCode', content.postalCode, 'Enter the PIN code.'],
    ['legalName', content.legalName, 'Enter the legal name of the business.'],
    ['businessType', content.businessType, 'Choose the type of business.'],
    ['taxpayerType', content.taxpayerType, 'Choose your GST registration type.'],
  ];
  for (const [field, value, message] of required) {
    if (!has(value) && !issues.some((i) => i.field === field)) add(field, message);
  }
  if (content.fashionGroups.length === 0) add('fashionGroups', 'Choose at least one group your boutique sells to.');
  if (has(content.description) && content.description.trim().length < DESCRIPTION_MIN_FOR_SUBMIT) {
    add('description', `Write at least ${String(DESCRIPTION_MIN_FOR_SUBMIT)} characters so customers know what you sell.`);
  }

  const registered = content.taxpayerType !== '' && content.taxpayerType !== 'unregistered';
  if (registered && !has(content.gstin)) add('gstin', 'Enter your GSTIN. It is required for GST-registered businesses.');
  if (registered && has(content.gstin) && isFormatValidGstin(content.gstin) && content.stateCode !== '' && content.gstin.slice(0, 2) !== content.stateCode) {
    add('gstin', 'The GSTIN state code does not match the state of the boutique address.');
  }
  if (!content.declarationAccepted) add('declarationAccepted', 'Confirm that the details are correct.');
  return issues;
}

/** A submit problem found by the v2 rules. `pan` is not a content field; it is the separate tax identity. */
export interface SubmitIssueV2 {
  field: ApplicationField | 'pan';
  message: string;
}

/**
 * Submit rules v2 for the seven-screen onboarding (Step 03B, owner D3). Mirrors the database's
 * `seller_private.submit_issues`; the server is the authority, this only lets screens say the same.
 * Not asked by the seven screens, so not required: GST registration type (the reviewer records it),
 * fashion groups, description, and a typed contact email/phone (the verified ones are used).
 */
export function applicationSubmitIssuesV2(content: ApplicationContent, context: { hasTaxIdentity: boolean }): SubmitIssueV2[] {
  const issues: SubmitIssueV2[] = applicationContentIssues(content, 'draft').map(({ field, message }) => ({ field, message }));
  const has = (value: string) => value.trim() !== '';
  const add = (field: SubmitIssueV2['field'], message: string) => {
    if (!issues.some((issue) => issue.field === field)) issues.push({ field, message });
  };
  const unregistered = content.taxpayerType === 'unregistered';
  const registered = !unregistered && has(content.gstin);
  if (!unregistered && !has(content.gstin)) add('taxpayerType', 'Tell us whether your business is GST-registered, and add your GSTIN if it is.');
  if (registered && !has(content.legalName)) add('legalName', 'Enter your legal business name.');
  if (registered && content.stateCode !== '' && content.gstin.slice(0, 2) !== content.stateCode) {
    add('gstin', 'The GSTIN state code does not match the state of your store address.');
  }
  if (!has(content.storeName)) add('storeName', 'Enter your store name.');
  if (!has(content.contactName)) add('contactName', 'Enter the store owner’s full name.');
  if (content.businessType === '') add('businessType', 'Choose your business type.');
  if ((content.storeCategories ?? []).length === 0) add('storeCategories', 'Choose at least one category.');
  if (!has(content.addressLine1)) add('addressLine1', 'Enter the building, street or premises.');
  if (!has(content.city)) add('city', 'Enter the city or town.');
  if (content.stateCode === '') add('stateCode', 'Choose the state.');
  if (!has(content.postalCode)) add('postalCode', 'Enter the PIN code.');
  if ((content.weeklyHours ?? []).length === 0) add('weeklyHours', 'Add opening hours for at least one day.');
  if (unregistered && !context.hasTaxIdentity) add('pan', 'Add your PAN details. They are required for businesses without GST.');
  return issues;
}

/** The current seller agreement (Step 03B, D8). `isTemporary` marks the local test text, which is not legal terms. */
export const SellerAgreementSchema = z.object({
  version: z.string().min(1).max(40),
  title: z.string().min(1).max(200),
  body: z.string().min(1).max(20000),
  sha256: z.string().regex(/^[0-9a-f]{64}$/),
  isTemporary: z.boolean(),
});
export type SellerAgreement = z.infer<typeof SellerAgreementSchema>;

/** Normalises what the applicant typed before it is saved (trim, GSTIN upper case). */
export function normaliseApplicationContent(content: ApplicationContent): ApplicationContent {
  const trimmed = Object.fromEntries(
    Object.entries(content).map(([key, value]) => [key, typeof value === 'string' ? value.trim() : value]),
  ) as ApplicationContent;
  return { ...trimmed, gstin: trimmed.gstin.toUpperCase(), fashionGroups: [...new Set(content.fashionGroups)] };
}

/* ------------------------------------------------------------------ */
/* Application record                                                  */
/* ------------------------------------------------------------------ */

export const APPLICATION_ACTORS = ['applicant', 'myoon_reviewer'] as const;
export const ApplicationActorSchema = z.enum(APPLICATION_ACTORS);

export const ApplicationFieldIssueSchema = z.object({
  field: ApplicationFeedbackFieldSchema,
  message: z.string().min(1).max(300).transform(maskPanLike),
});
export type ApplicationFieldIssue = z.infer<typeof ApplicationFieldIssueSchema>;

/** The MYOON reviewer's latest decision. Only the reviewer (admin side) writes it. */
export const ReviewerFeedbackSchema = z.object({
  decision: z.enum(['changes_requested', 'approved', 'rejected']),
  message: z.string().min(1).max(1000).transform(maskPanLike),
  fieldIssues: z.array(ApplicationFieldIssueSchema).max(20),
  decidedAt: TimestampSchema,
});
export type ReviewerFeedback = z.infer<typeof ReviewerFeedbackSchema>;

export const ApplicationHistoryEntrySchema = z.object({
  id: z.string().min(1),
  status: ApplicationStatusSchema,
  actor: ApplicationActorSchema,
  note: z.string().max(1000).nullable(),
  at: TimestampSchema,
});
export type ApplicationHistoryEntry = z.infer<typeof ApplicationHistoryEntrySchema>;

export const SellerApplicationSchema = z.object({
  applicationId: ApplicationIdSchema,
  status: ApplicationStatusSchema,
  /** Compare-and-set token for save, submit and withdraw. */
  revision: z.number().int().min(1),
  content: ApplicationContentSchema,
  /** Set only by MYOON. An applicant-entered GSTIN is never shown as verified. */
  gstinVerification: z.enum(['unverified', 'verified', 'rejected']),
  /** No geocoding in this stage. MYOON verifies the map pin after approval. */
  locationVerification: z.enum(['not_verified', 'verified']),
  feedback: ReviewerFeedbackSchema.nullable(),
  history: z.array(ApplicationHistoryEntrySchema),
  /** The store approval created, if any. Its own status is a store status, not this one. */
  resultingStoreId: StoreIdSchema.nullable(),
  createdAt: TimestampSchema,
  updatedAt: TimestampSchema,
  submittedAt: TimestampSchema.nullable(),
  decidedAt: TimestampSchema.nullable(),
  // Contract v2 (Step 03B), optional so older responses and fixtures stay valid:
  /** Set only by MYOON. A seller without GST cannot be approved until this is `verified` (D9). */
  enrolmentVerification: z.enum(['unverified', 'verified', 'rejected']).optional(),
  /** True when contactEmail/contactPhone are the seller's verified business email and login phone. */
  contactVerified: z.boolean().optional(),
  /** The seller agreement version accepted at submission. */
  agreementVersion: z.string().min(1).max(40).nullable().optional(),
});
export type SellerApplication = z.infer<typeof SellerApplicationSchema>;

/** Error codes the proposed RPCs return (business rules and concurrency). */
export const APPLICATION_ERROR_CODES = [
  'LIVE_APPLICATION_EXISTS',
  'ALREADY_APPROVED',
  'EXISTING_SELLER',
  'APPLICATION_UNDER_REVIEW',
  'APPLICATION_FINALIZED',
  'APPLICATION_INCOMPLETE',
  'REVISION_MISMATCH',
  'IDEMPOTENCY_KEY_REUSED',
  // Contract v2 (Step 03B)
  'NOT_FOUND',
  'NOT_REGISTERED',
  'INVALID_CONTENT',
  'RATE_LIMITED',
  'AGREEMENT_NOT_CURRENT',
  'CONTACT_NOT_VERIFIED',
] as const;
export type ApplicationErrorCode = (typeof APPLICATION_ERROR_CODES)[number];
