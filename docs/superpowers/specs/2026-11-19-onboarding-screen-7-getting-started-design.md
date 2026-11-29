# Onboarding Screen 7 — Getting started (design note)

Route: `/onboarding/status` (`GettingStartedPage`), step 7 of 7, under `RequireSession`. Read-only: it shows the caller's application record and seller context as they are. It never saves, submits, withdraws, decides, activates or grants anything. `/apply/status` (the older status page, with Withdraw and History) and the `/apply` flow are unchanged; `RootRedirect` still lands applicants on `/apply/status`.

## Data sources (no new ports, no contract or SQL change)

- `useApplication()` — the existing application query (`SellerApplicationRepository.get`).
- `useSellerContextQuery()` — the existing memberships query; the store an approval created is shown only if the caller has an active membership in it.
- `useSavedDetails()` — Screens 2–5's detail queries (moved unchanged from `ReviewPage` into `review-queries.ts`), used only for a draft, to tell which steps are complete via Screen 6's `buildReview`.
- Labels: `APPLICATION_STATUS_COPY`, `FIELD_LABELS`, `STORE_STATUS_LABELS`; dates via `formatDateTime`.

## States (contract statuses only)

| Status | Heading | Action |
|---|---|---|
| none / `draft` | Your application is not submitted yet (+ submission not available yet) | Review application → `/onboarding/review` |
| `submitted` | Your application is under review | none; "What happens next?" lists the review order, explicitly not live progress |
| `changes_requested` | Your application needs some updates | Review details → `/onboarding/review`; each reviewer field issue links to its onboarding screen, or to `/apply?step=…` for fields no onboarding screen edits |
| `approved` | Your seller application has been approved | Go to seller dashboard → `/s/:storeId` only with an active membership (StoreScope checks again); store status shown separately; next-step links to existing store routes |
| `rejected` | Your application was not approved | none; reviewer's stored message only |
| `withdrawn` | You withdrew your application | none |

"Message from MYOON" appears whenever the record has reviewer feedback. Application details: application ID, store name, legal name, account email, status, submitted (or "Not submitted"), last updated, decided (if any), store status (if a store is linked). No PAN, bank number, OTP or token is read.

Sidebar and progress: steps 1–6 are done only when `submittedAt` is set. A draft shows the account step plus each screen whose details are complete; step 6 is never done without a submission. `OnboardingShell`/`Progress` gained an optional `completed` list; Screens 2–6 don't pass it and render as before.

## Fixture and production safety

- Each status is a seeded synthetic persona. The fixture-only "Development only: preview another status" panel signs in as another persona (`useStartFixtureSession`), changing no application.
- A fixture-only line in the status block: "Preview: this status comes from synthetic fixture data. No MYOON reviewer has seen it." Both are compiled out of release builds; the bundle scan checks for them.
- Any query error fails closed with an error card (`not_configured`: "Your application status isn't available in this build yet.").

## Not available / open decisions

- No support channel exists, so there is no "Need help?" section.
- The seven-screen journey can't reach Screen 7 by submitting: Screen 6's Submit stays disabled until the seller agreement, fees, consent policy and submission backend exist.
- Re-application after rejection or withdrawal (cooldown policy) is not offered here; `/apply/status` still has its existing action.
- No per-area review status exists in the contract, so review progress can't be tracked.
- When `/apply` and `/apply/status` retire, and whether the landing route should become Screen 7.

## Final polish (2026-11-19)

1. **Application ID.** The real `applicationId` is unchanged but secondary: 0.875rem, muted, wraps on narrow screens. A copy button (`Copy application ID`, copy icon) writes the exact ID with the Clipboard API; an always-present `role="status"` region says "Copied", or "Couldn't copy. Select the ID to copy it." when the browser refuses or has no clipboard. No shorter reference is invented; one can come from the backend later.
2. **Progress before submission.** Until `submittedAt` is set (no application, draft, or a draft withdrawn before submission), the bar reads "Application status" with "N of 7 steps completed", only completed steps are purple, and no step is current: step 7 is neutral in both the rail and the bar. After a submission the page keeps "Step 7 of 7" with steps 1–6 purple and step 7 turquoise. `OnboardingShell`/`Progress` accept `step: null`, a `label` and a `detail`; Screens 1–6 pass none of these and render as before.
3. **Get your store ready.** Four whole-row links (store, clock, package and inventory icons, label, chevron), divided by thin Silver rules, 56px rows, purple icons, lavender hover, visible focus. Each row appears only when `roleHasCapabilityHint` allows its capability for the membership's role and store status (`store.edit_profile_hours`, `catalog.manage`, `stock.adjust`), the same hint the dashboard uses; every route checks again. No membership means no rows and no dashboard link.
