# Onboarding Screen 6 — Agreement and review (design note)

Route: `/onboarding/review` (`ReviewPage`), step 6 of 7. Screen 5's Save now goes here. Review only: this screen never submits, never saves a declaration and never records acceptance of anything.

## What it reads (no new ports, no contract or SQL change)

| Group | Source | Shown |
|---|---|---|
| Account | session label only | Email = signed-in label. Mobile number and email verification: "Not available" (no port reads them back). No Edit link: no screen edits the account. |
| Business and tax | application content; `TaxIdentityRepository` (non-GST) | GST yes: legal name, GSTIN masked `33••••••••••1Z7`, state from the GSTIN, verification label from the existing `gstinVerificationState` ("Not yet verified" for a draft). GST no: name as per PAN, masked PAN from the port. |
| Store profile | application content; `StoreProfileRepository` | store name, owner name, business type, categories; logo/storefront "Not added" or, in fixture builds only, "Preview added, not uploaded" (release builds say "Added"; the fixture wording is compiled out and the bundle scan checks it). |
| Location and hours | application content; `StoreLocationRepository` | address, landmark if any, city, state, PIN; hours grouped by runs of equal days, overnight shown "(next day)"; closed days. No pickup, no map, no coordinates. |
| Bank and payouts | `BankDetailsRepository` | holder, masked number, IFSC. No verification status (the port has none). |

Queries reuse Screens 2–5's query keys, so values are shared and only masked values are cached. Any query error fails closed (error card); `not_configured` says the review isn't available in this build. A non-editable application shows the existing locked card.

Missing values read "Not provided"; a group missing something required shows "Details missing" and is named in one line at the top. Completeness: business (GSTIN + legal name, or a saved PAN), store (name, owner, type, ≥1 category), location (line 1, city, state, PIN, ≥1 open day), bank (saved).

## Agreement, fees, confirmation

No approved seller agreement, fee schedule or signature policy exists in the repository (only research notes and open-decision lists; one research note mentions a "10% commission", which is not approved and is not used). The screen therefore shows:

- Seller agreement: "Seller terms are being finalized" with one sentence.
- Fees and payouts: one sentence, no figures.
- Confirmation: one non-binding checkbox, "I confirm that the information I provided is accurate.", described as "This is not acceptance of the seller agreement." It is page state only; `declarationAccepted` is not written. There is no terms-acceptance control.

Submit application is natively `disabled` (final refinement, 2026-11-17): it cannot be clicked or reached by keyboard, has no handler, and the page has no form to submit. The reason is the visible note beside it, "Submission opens once the seller agreement and fees are published." (also its accessible description). `applications.submit` and `save` are never called; the application stays a draft. `/apply` and its submission are unchanged.

## Open decisions before real submission

Approved, versioned seller agreement; commission, fees and payout terms; consent and e-signature policy (record of version, time, and method); where the declaration and acceptance are stored; production persistence for the PROPOSED ports (tax identity, store profile, location, bank); a read path for the verified mobile number and email verification state; GST/PAN and bank verification providers; whether Screen 6 replaces `/apply`'s submission and when `/apply` retires; Screen 7.
