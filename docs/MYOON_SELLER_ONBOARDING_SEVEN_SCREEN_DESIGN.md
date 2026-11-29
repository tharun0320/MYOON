# MYOON Seller Portal — Seven-Screen Onboarding: Integration Design

**Date:** 2026-11-15 · **Status:** Design for approval. Nothing is built. No SQL is changed or deployed.

Sources read:
- The approved design preview: `docs/design-previews/myoon-onboarding-fable-v1/` (approved by the owner on 2026-11-15)
- The current onboarding: `seller_portal/src/features/onboarding/`, `seller_portal/src/fixtures/applications.ts`, `application-seed.ts`
- The contract: `packages/contracts/src/domain/seller-application.ts`, `rpc/seller-application.ts`, `domain/store-management.ts` (weekly hours)
- `docs/MYOON_SELLER_S1B4B2_ONBOARDING_DESIGN.md` and its remediation
- *MYOON Seller Onboarding Teardown* (PDF, text only)

## 1. Intent

Replace the five-step `/apply` form with the seven-screen experience the owner approved, so a boutique owner applying to MYOON meets the premium, mobile-first flow from the first screen. The security rules of the current onboarding stay exactly as they are.

The Seller Portal has no backend. Every screen runs against a simulated server ("fixtures") that enforces the rules a real server would, and the application functions are proposals with no SQL. So "integration" here means three things change together: the portal screens, the shared application contract, and the simulated server with its tests.

## 2. Goals, non-goals, anti-goals

**Goals**
- The approved look, layout and interactions, at 1440, 1280, 768, 390 and 360.
- Every behaviour of the current onboarding carries over (section 7).
- New answers (non-GST route, map pin, pickup, weekly hours, signature) are part of the proposed contract and enforced by the simulated server, like every other portal screen.
- `npm run verify:seller`, the onboarding e2e tests and the axe checks pass.

**Non-goals**
- No Supabase, SQL, real sign-in, GST, PAN, bank, maps or upload service.
- No change to the Customer App, the Admin Panel, or any portal screen outside onboarding.
- No new npm dependency.
- No Git commit or push.

**Anti-goals** (the result fails if any of these is true, even if it works)
- A screen in the portal that only looks like it saves.
- Anything an applicant enters shown as verified.
- An invented fee, legal term, enrolment ID or official status.
- Another portal screen looking different after this work.

## 3. Constraints

- `seller_portal` and `packages/contracts` are **not under version control**. Replacing a file has no undo, so the build starts with a recovery copy (section 9).
- The prototype's token names (`--s-5`, `--fs-body`, …) collide with the portal's, with different values (16px body and 48px controls against 15px and 44px). The prototype's CSS cannot be dropped in as it is.
- The portal's bundle scan (`scripts/scan-bundle.mjs`) fails the build on anything shaped like an Indian mobile number or an email address outside `*.invalid`. The prototype's placeholders and sample values (for example a ten-digit sample mobile and an `example.in` email) must be replaced with scan-safe ones, as the existing seeds do.
- The e2e suite drives the installed Microsoft Edge at 360, 768 and 1280, because Smart App Control blocks Playwright's bundled browser on this machine. The 390 and 1440 captures are taken by setting the viewport inside the screenshot spec, not by adding projects.
- Application approval stays separate from store approval. Decisions stay admin-side only.
- The save input stays a strict object: status, verification, reviewer and store fields are refused.

## 4. Approaches

| | Approach | Trade-off |
|---|---|---|
| A | **Replace in place** inside `features/onboarding`, extending the contract and the simulated server. **Chosen.** | One flow, one set of tests. Needs the recovery copy because there is no version control. |
| B | Build at a second route and switch later | Useful when something is live. Here nothing is, and the contract would have to serve both shapes. |
| C | Re-skin the five steps | Least work, but not the approved structure. |

Scope, chosen by the owner: **all seven screens, in two stages**. This document designs stage one in full and outlines stage two (section 10), which gets its own design pass after stage one is accepted.

## 5. Stage one: the flow

`/apply` becomes five steps, and `/apply/status` takes the design of the approved screen 7.

| Step id | Approved screen | Stage-one content |
|---|---|---|
| `contact` | 1 | Mobile and email as contact details. No OTP and no account creation yet |
| `business` | 2 | GSTIN yes/no branch |
| `boutique` | 3 | Boutique identity and the live customer preview |
| `location` | 4 | Address, map pin, pickup, weekly hours |
| `review` | 6 | Summaries, commercial terms, agreement, signature, submit |
| (`/apply/status`) | 7 | Under review, timeline, what stays locked |

- The address stays `/apply?step=<id>`, so reviewer "fix this" links and `new=1` keep working.
- The progress indicator shows these five steps only. Steps that do not exist yet are not shown disabled.
- A draft resumes at the first incomplete step, as today.

## 6. Stage one: the contract

All changes are to the **proposed** `ApplicationContentSchema`. Nothing deployed depends on it.

### 6.1 Field map

| Step | Field | Change |
|---|---|---|
| contact | `contactPhone`, `contactEmail` | Unchanged |
| business | `taxpayerType` | Unchanged values. "No GSTIN" sets `unregistered`; "Yes" reveals the fields below |
| business | `gstin` | Unchanged (pattern, check digit, cleared when unregistered) |
| business | `legalName` | Unchanged. Labelled "Legal name as on your GST registration" or "Name as per PAN" by route |
| business | `pan` | **New.** 10 characters, `AAAAA9999A` format. Required at submit when unregistered; must be empty on the GST route |
| business | `gstEnrolmentId` | **New.** Optional free text, up to 30 characters, non-GST route only. No format is claimed and none is generated |
| business | `tradeName`, `registrationNumber` | Unchanged, optional, shown under "Optional details" |
| boutique | `storeName`, `fashionGroups`, `description`, `businessType` | Unchanged (`businessType` moves here from business) |
| boutique | `categoryLabel` | Unchanged. Labelled "What you're known for" |
| boutique | `ownerName` | **Renamed** from `contactName`. The person MYOON contacts about the application |
| boutique | `logoTone` | Unchanged placeholder |
| boutique | `storefrontPhotoTones` | **Replaces** `coverTone`. Zero to three placeholder indexes. Still no upload |
| location | `addressLine1`, `addressLine2`, `city`, `stateCode`, `postalCode` | Unchanged, including the 240-character rule |
| location | `locationPin` | **New.** `{ latitude, longitude }` or null. Required at submit |
| location | `pickupFromAddress` | **New.** Boolean |
| location | `weeklyHours` | **New.** Array of the existing `StoreHourSchema`; a day with no entry is closed |
| review | `declarationAccepted` | Unchanged key. It now records the agreement confirmation |
| review | `signatureMethod` | **New.** `''`, `typed` or `drawn` |
| review | `signatureName` | **New.** Up to 100 characters. Required at submit when the method is `typed` |

### 6.2 Rules (drafts must be well formed; submissions must also be complete)

- **Route:** the GST route is "taxpayer type is registered, or a GSTIN is present". The yes/no choice is not stored separately.
- **Tax identifiers never mix:** unregistered means no GSTIN (existing rule); a registered type means no PAN and no enrolment ID. Both apply to drafts.
- **State:** the GSTIN state must match the address state (existing). The location step shows the state locked to the GSTIN state on the GST route.
- **Hours:** `validateWeeklyHours` must pass in drafts and submissions, including overnight periods and Sunday into Monday. A submission needs at least one open period.
- **Pin:** latitude within ±90, longitude within ±180. `locationVerification` stays `not_verified` and only MYOON can change it.
- **Signature:** a submission needs a method. `typed` needs `signatureName`.
- **Unchanged:** one live application, edits only in draft and changes-requested, compare-and-set revisions, idempotent request ids, existing-seller refusal, strict input.

### 6.3 What is deliberately not in the contract

Commercial terms (all four read "To be finalized"), agreement text (an outline, no legal wording), bank details, OTP state and the strokes of a drawn signature.

## 7. Stage one: the screens

### 7.1 Carried over from the current onboarding

Each of these has tests today. Every existing test case is kept, adapted to the new screens, or retired with a written reason; the builder produces that list before deleting a test.

- Reviewer feedback: the message, per-field notes on the right step, and "fix this" links.
- Error summary that takes focus once per attempt; its links open the right step, keep the error and focus the field.
- Conflict recovery: a stale revision or a draft created in another tab offers "Load the latest saved version" and keeps unsaved answers until then.
- New application after a rejection or withdrawal, intact on every step.
- Existing sellers see a notice, not the form. A submitted application is locked.
- Withdraw, from a focus-trapped dialog.
- Approved: the store it created, with its separate store status; the in-preview approval notice.
- Loading, error and retry states. The fixture banner and the fixture note.
- One account's draft never appears for the next account.

### 7.2 What changes in behaviour

- **Continue saves.** Continue checks the step, saves the draft through the repository, then moves on. If the save cannot be confirmed, the applicant stays on the step with a notice; retrying is safe. A separate "Save draft" still saves a partial step.
- **A new application after a rejection or withdrawal** is created by its first Continue or Save draft. Until then `new=1` keeps the form new on every step, as today; after it, the new draft is simply the current application.
- **Draft status** reads "Not saved yet", "Unsaved changes", "Saving…" or "Saved at …", from the real save result.
- **Layout:** a new onboarding layout replaces `ApplicantLayout` for both pages: the blueberry rail with the step list at 1024px and wider, a top bar with progress segments below that, and a sticky action bar on small screens. "Signed in as … / Sign out" moves into the rail (desktop) and the top bar (mobile).
- **The prototype's "Preview tools" menu is not ported.** The portal's fixture personas do that job.

### 7.3 Screen notes

- **Contact:** the approved screen-1 layout with the shopfront illustration. Mobile is formatted as typed. The step is titled "Your contact details" in stage one, because the applicant is already signed in; the approved headline "Create Your MYOON Seller Account" returns in stage two, when the screen really creates or verifies an account. Both values are labelled as not verified.
- **Business:** two choice cards. GST route: GSTIN with live format and check-digit feedback, "Verification pending" kept separate, legal name, and a "GST scheme" select (regular, composition, SEZ unit), which the deployed tax profile needs. Non-GST route: name as per PAN, PAN, optional enrolment ID. The PAN is masked in the review summary.
- **Boutique:** as approved, with the live customer preview and the shopfront sign carrying the boutique name.
- **Location:** as approved. The map is the illustrative picker from the prototype, labelled as illustrative and "Pin placed, not verified". It maps the pin to synthetic coordinates inside one fixed sample area, and sits behind one component so a real map provider can replace it. Keyboard placement stays.
- **Review:** summaries with Edit, the four "To be finalized" terms, the agreement outline, typed or drawn signature. A drawn signature is checked on the device and only its method is recorded (section 11, call 6), so it is drawn again after a reload and before a resubmission.
- **Status:** the approved "under review" hero and "what stays locked until approval". The timeline is driven by the application's real history instead of a static illustration. The getting-started checklist waits for stage two.

## 8. Stage one: where the code goes

- `packages/contracts/src/domain/seller-application.ts`: fields, steps, rules. Tests in `packages/contracts/test/seller-application.test.ts`.
- `seller_portal/src/fixtures/applications.ts`, `application-seed.ts`: the simulated server follows the new rules; every persona's content is updated; at least one persona uses the non-GST route.
- `seller_portal/src/features/onboarding/presentation/`: the new layout, five step components, the status page, and a `ui/` folder holding the components ported from the prototype (fields with counters, choice cards, switch, status pill, notice, review summary, shopfront illustration, icons).
- `seller_portal/src/shared/styles/onboarding.css`: replaced by the ported styles. Every class is prefixed `onb-` and every token is declared as `--onb-*` on the layout root.
- **Not touched:** `shared/ui`, `tokens.css`, every other feature and stylesheet. The shared dialog-focus hook and the loading and error states are reused as they are.
- Tests: `onboarding.test.tsx`, `fixtures/applications.test.ts`, `e2e/onboarding.spec.ts`, `e2e/screenshots-onboarding.spec.ts` (all five widths), and the onboarding sections of `e2e/a11y.spec.ts`.

**Done means:** `npm run verify:seller` passes; the onboarding e2e and axe tests pass; screenshots of every step and status state exist at the five widths and have been inspected; no file outside the lists above has changed.

## 9. Recovery copy

Before any edit, copy every file that will be replaced or modified to `docs/recovery/2026-11-15-onboarding-five-step/`, keeping relative paths, and confirm the copy by file count and size. That folder is outside every build and lint path.

## 10. Stage two (outline only)

Each item needs an owner decision before it can be designed. None blocks stage one.

| Screen | What it adds | Decision needed |
|---|---|---|
| 1, account | Mobile OTP and the approved headline, behind a proposed verification contract with a synthetic code in fixture mode | The sign-in method, and whether this screen is the sign-up itself or a step for someone already signed in |
| 5, payouts | Bank details behind their own proposed contract, never inside the application record; the server returns masked values only | Whether payouts are collected before or after approval; the banking partner |
| 7, getting started | First product draft and stock before approval | Whether an applicant may hold catalogue drafts before a store exists, and where they live |

Also waiting on decisions: a map provider, image uploads, final fees and agreement text, and a legally valid e-signature record.

## 11. Calls I made (please check these)

1. **Screen 1 in stage one** is a contact-details step with a working title, not account creation.
2. **`contactName` is renamed `ownerName`**, one name field instead of two.
3. **A "GST scheme" select is added** to the GST branch. The prototype did not have it; the deployed tax profile needs the value and I did not want to assume "regular".
4. **`tradeName` and `registrationNumber` stay**, as optional fields under "Optional details".
5. **The map pin saves synthetic coordinates** from an illustrative map, required at submit, never verified.
6. **A drawn signature is not stored.** Only the method is recorded; storing the drawing belongs with the e-signature decision. The alternative is typed-only until then.
7. **The getting-started checklist is left out of stage one** rather than shown with disabled items.
8. **The ported components stay inside onboarding**, with prefixed classes and tokens, so no other screen changes. Promoting them to the shared kit is a later decision.
9. **The recovery copy goes in `docs/recovery/`.** Say if you would rather it went to your backups folder.

## 12. Left to the builder

Component and file names inside `presentation/`; how the prototype's CSS is split; the exact test-by-test mapping; which persona takes the non-GST route; the wording of new validation messages, in the voice of the existing ones; what the timeline shows for each application status.

Two things are fixed, not left open:
- Every field, including `locationPin` and `weeklyHours`, has one focusable control carrying its field name, so error-summary and reviewer links can reach it.
- With pickup switched off, `pickupFromAddress` is saved as false and the screen says a separate pickup address is not supported yet. It does not promise what MYOON will do about it.

The one-line onboarding entry in `seller_portal/README.md` is updated to match.
