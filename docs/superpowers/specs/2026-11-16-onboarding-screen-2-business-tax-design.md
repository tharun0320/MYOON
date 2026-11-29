# Seller onboarding Screen 2 — Business and tax (design note)

Status: owner chose Option A on 2026-11-16 (the approved prototype's Business and tax screen). This note records how it is built and the calls made while building.

## Intent

Step 2 of the seven-screen onboarding. One question first — "Do you have a GSTIN?" — then only what that answer needs. Same visual language as the approved Screen 1 (`/register`): brand palette, Inter, header, "Step N of 7" with seven segments, plain card.

- **Yes:** GSTIN (live pattern and check-digit check), legal business name, state read from the GSTIN's first two digits ("State derived from your GSTIN."), and a verification status kept apart from the format check.
- **No:** name as per PAN, PAN, GST Enrolment ID (optional), and a notice that selling without GST is subject to MYOON policy.

## Non-goals and anti-goals

- No trade name, business type or registration number on this screen (owner instruction).
- No real PAN or Enrolment ID collected or kept; no SQL; no government verification; nothing added to `@myoon/contracts`; no change to the deployed backend.
- Screen 1, the old `/apply` form, and other screens are not changed. `/apply` keeps working on the same application record.

## Where it lives

`/onboarding/business`, behind the same signed-in guard as `/apply`. Screen 1 and the landing rule are untouched, so today a seller reaches it by URL; wiring Screen 1 → Screen 2 is left for when the seven screens replace `/apply`. "Save and continue" goes to `/apply`, whose first step is the boutique profile (Screen 3's subject).

## Data mapping (existing contract unchanged)

Screen 2 reads the caller's application (`applications.get`) and saves the full content back (`applications.save`, strict `ApplicationContentSchema`, revision-checked), changing only these fields:

| Answer | `gstin` | `legalName` | `taxpayerType` |
|---|---|---|---|
| Yes | the GSTIN | the legal name | kept if `regular`/`composition`/`sez`; reset to `''` if it was `unregistered` |
| No | `''` (the contract forbids a GSTIN with `unregistered`, same as `/apply`'s switch) | unchanged | `unregistered` |

Not invented: for "Yes", the GST registration type (regular, composition or SEZ) is **not** asked here and is not guessed; it stays empty until collected later (the old `/apply` business step today; the review screen in the seven-screen flow). `tradeName`, `businessType` and `registrationNumber` are not touched; `/apply` still asks for them and still enforces them on submit. Revisiting the screen pre-selects the answer from the record (`unregistered` → No; a GSTIN or a registered type → Yes).

## PAN and Enrolment ID: proposed, undeployed port

`TaxIdentityRepository` in `seller_portal/src/features/onboarding/domain/tax-identity-repository.ts`, marked PROPOSED / NOT DEPLOYED (same pattern as Screen 1's registration port). `get` returns the name, the Enrolment ID and a **masked** PAN only; `save` takes the full PAN; `clear` removes it.

- Fixture adapter: keeps values **in memory only** (never sessionStorage), and accepts only synthetic values — a PAN whose fourth letter is `Z` (no real PAN uses Z as its holder-type letter) and an Enrolment ID starting `TEST`. Anything else is refused with a message telling the person not to enter real data.
- Every other build: refuses (`not_configured`); the screen shows the safe "not connected" message and nothing is kept.
- Choosing "Yes" and saving clears any saved PAN details (they are only needed for the non-GST route).
- For a real backend later: PAN is sensitive; needs encrypted storage, access limited to the owner and reviewers, retention rules, and an owner decision on verification. None of that exists yet.

## Validation

Client-side on "Save and continue": an answer is required; GSTIN required, contract pattern and check digit (same messages as the contract); legal name 1–200; name as per PAN 1–200; PAN `^[A-Z]{5}[0-9]{4}[A-Z]$` (required unless one is already saved); Enrolment ID optional, letters and digits, up to 20. The server (fixture) re-checks the application with the contract rules and the PAN with the synthetic-only rule. Errors are shown on the field, the first invalid field takes focus, and a whole-step problem shows as one alert.

## Calls made while building (owner can override)

- A desktop rail listing the seven steps (as in the prototype), collapsing to the segment indicator below 1024px.
- A fixture-only "Development only: test values" panel listing the synthetic GSTIN, PAN rule and Enrolment rule, compiled out of release builds like Screen 1's.
- A submitted, approved, rejected or withdrawn application shows a short notice with a link to the status page instead of the form.

## Refinements (owner, 2026-11-16)

- "Boutique profile" is now "Store profile" in the step list; MYOON is a general marketplace.
- The state readout's hint is "State derived from your GSTIN." No business-location rule is implied.
- Verification status: "Not yet verified" until a review has actually started; "Pending verification" only for a submitted application (the form is locked then, so it is not normally seen here); "Verified" / "Could not be verified" only when MYOON recorded that result for the same GSTIN. PAN details have no verification, so they always show "Not yet verified". The format and check-digit line stays separate.
- Screen 1 now ends with email verification and continues to this screen (`/onboarding/business`) for a new account.
