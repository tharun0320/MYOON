# MYOON seller onboarding — seven-screen design preview (Fable v1)

A runnable, interactive prototype of the seven-screen flow proposed in *MYOON Seller Onboarding Teardown* (15 Nov 2026). It is a design preview only: nothing here touches `seller_portal`, the Customer App, the Admin Panel, Supabase or SQL, and nothing is sent anywhere.

## Run it

From this folder (uses the workspace's already-installed React, Vite, fonts and `@myoon/contracts`; nothing to install):

```bash
node ../../../node_modules/vite/bin/vite.js
```

Then open <http://localhost:5199/>.

| Link | Opens |
|---|---|
| `/#/step/1` | An empty application, as a new seller sees it |
| `/#/step/3?demo=1` | Any step (1–7) pre-filled with the synthetic sample boutique |
| "Preview tools" (top right) | Fill sample details, jump to the submitted state, or restart |

The synthetic OTP is `246810` and is shown on screen. The sample GSTIN, IFSC (`MYON0001234`) and account number are made up.

```bash
node scripts/verify.mjs    # end-to-end walkthrough + axe WCAG A/AA on all screens (46 checks)
node scripts/capture.mjs   # screenshots at 1440, 1280, 768, 390, 360 + overflow and tap-size checks
```

## Screenshots

`screenshots/<width>-<n>-<screen>.png` for all seven screens at all five widths (35 files), plus `…-state-…` captures at 1440 and 390: empty sign-up, OTP entry, non-GST branch with validation errors, and a drawn signature.

## Structure

```
src/
  styles/tokens.css        design tokens (palette, type scale, 8-pt spacing, radii, motion)
  styles/base.css          reset, focus ring, reduced motion
  styles/components.css    shell, rail, progress, buttons, fields, choice cards, status, notices…
  styles/screens.css       screen-specific pieces (preview card, map, hours, signature, timeline)
  state/draft.ts           draft model, sample data, per-step validation, safe persistence
  state/PreviewContext.tsx draft + in-memory sensitive state + saved-draft state
  components/
    OnboardingLayout.tsx   layout, action bar, error summary, draft status, useStepForm()
    ProgressNav.tsx        step list (desktop rail) / seven segments (mobile)
    ui.tsx                 Button, FieldGroup, TextField, SelectField, TextAreaField,
                           ValidationMessage, ChoiceCard, Checkbox, Switch, Status, Notice, Section
    ReviewSummary.tsx      summary card with Edit
    ChecklistItem.tsx      getting-started checklist row
    Storefront.tsx         shopfront illustration, sample photos, logo monogram
    Icon.tsx               one stroke icon set
  screens/                 Account, Business, Boutique, Location, Bank, Review, Welcome
```

## Deliberate design decisions

1. **The shopfront sign is the identity moment.** One original illustration runs through the flow: the sign reads "Your boutique name" on screen 1, takes the seller's own name on screen 3's customer preview, and hangs an "Under review" door sign on screen 7. It makes "customers will see this name" visible instead of a warning.
2. **A blueberry rail, a quiet page.** Brand colour is spent on one surface (the rail / mobile header). Forms sit on Pearl cards over Icy Glaze with Silver hairlines and a single shadow, used only on the customer preview card.
3. **Chocolate Brown is the text colour, Blueberry the heading colour.** Warm text on a cool ground is what keeps this from reading as generic SaaS.
4. **Dashed outline means "not real yet".** Preview labels, sample photos, the illustrative map, the bank preview and "To be finalized" fees all share one dashed treatment, so honesty about unbuilt parts is a consistent visual language rather than scattered disclaimers.
5. **Amber is reserved for "pending / not verified".** A correct format gets teal; verification stays amber and separate, on every screen where it applies.
6. **Fraunces + Instrument Sans**, the two families the Seller Portal already ships, so adopting this needs no new font dependency. 16px body so mobile inputs never zoom.
7. **Slate Gray `#788397` is not used for small text** (3.9:1 on white). Secondary text uses a darkened slate `#586174`; turquoise text uses `#006B6B`.
8. **Numbers only where there is a real sequence**: the progress steps and the two "how it works" lists.
9. **Motion only answers an action**: step change, GST branch reveal, checklist expand, pin move. All of it is removed under `prefers-reduced-motion`.
10. **Mobile is its own layout**: seven-segment progress, single column, a sticky action bar, 48px controls.

## Functional comparison with the PDF

| # | PDF screen and fields | In this prototype | Difference and why |
|---|---|---|---|
| 1 | Mobile, OTP, email | Mobile + synthetic OTP, email, terms notice | Matches. OTP is simulated and says so. No password (the PDF's MYOON table has none). |
| 2 | GSTIN? Yes: GSTIN, legal name and address fetched for confirmation. No: name as per PAN, PAN, Enrolment ID | Both branches. GST: format + check-digit validation, state read from the GSTIN, "Verification pending" kept separate | **Nothing is fetched**: legal name is typed, not looked up, because no GST integration exists. Enrolment ID is optional and typed, never generated (open question in the PDF). |
| 3 | Store name (shown to buyers), owner, business type, categories, 1–3 storefront photos | All of these, plus description, "known for", logo placeholder and a live customer preview | Categories use MYOON's deployed `fashion_group` values (womenswear, menswear, streetwear, footwear, luxury, accessories), not the PDF's men/women/kids/ethnic list. Photos are sample images; no upload. |
| 4 | Map pin, full address, floor and landmark, pickup toggle, hours per day | All of these, with multiple periods per day and overnight hours | Pin sits on an illustrative map and is labelled not verified. State is locked to the GSTIN state (PDF: "locked to the GST state"; also the existing contract rule). Address pre-fill from GST is not possible without the lookup. |
| 5 | Holder name, account number twice, IFSC with bank and branch looked up, instant verification | Holder, account ×2 (masked), IFSC format check, bank/branch preview | **No lookup and no instant verification**: shown as "Not verified" / "Pending". Bank details stay in memory only. |
| 6 | Fee summary, terms, signature typed or drawn | Review summaries, commercial terms, agreement outline, typed or drawn signature | Every fee is "To be finalized" (PDF open question). The agreement is an outline with no legal text. |
| 7 | Dashboard, "Under review" banner, checklist: verify email, add first products, set stock | Submitted confirmation, under-review status, verification timeline, checklist | Checklist follows the brief (first product draft, inventory, hours, track status); "verify email" is not included as email verification is not designed yet. Catalog preparation is a labelled concept. |

Rules kept from the existing five-step baseline: one application, locked once submitted; application approval separate from store approval; GSTIN pattern and check digit; GSTIN state must match the address state; formatted store address ≤ 240 characters; weekly-hours overlap rules including overnight and Sunday→Monday; nothing an applicant enters is ever shown as verified.

## Backend integrations a production version needs

1. Phone OTP sign-in and email verification (Supabase Auth or SMS provider).
2. `seller_applications` table and the save / submit / withdraw RPCs (Proposal 025), extended for the new fields: GST route, PAN details, owner, pin, pickup flag, weekly hours, agreement and signature.
3. GSTIN verification and legal-name/address fetch; PAN verification; a decision on Enrolment IDs.
4. Image upload, storage and moderation for logo and storefront photos.
5. Maps and geocoding for the pin, plus MYOON's location verification step.
6. IFSC directory lookup and bank-account verification (penny-drop or name match) through a banking partner; encrypted storage of bank details.
7. Final fees, payout schedule and Seller Agreement text; a legally valid e-signature record.
8. Admin review (`admin_seller_applications_decide`, Proposal 030) feeding a live verification timeline, with per-item "fix this" feedback.
9. Authorization for pre-approval catalog work: a decision on whether an applicant may hold product and stock drafts before a store and membership exist, and where those drafts live.
10. Server-side draft persistence and resume across devices.

## Limitations and things not verified

- **The PDF's page-4 flowchart was read as text only.** No PDF renderer is installed here, so the diagram itself was not viewed; the flow follows the page-4 caption and the page-5 table.
- Tested in Chromium only (Playwright), not Safari, Firefox or a physical phone. Native time pickers and the signature canvas in particular should be tried on iOS and Android.
- No screen-reader pass. axe-core reports no WCAG A/AA violations on all seven screens at 390 and 1440, and keyboard paths were exercised by script, but that is not a substitute for a manual VoiceOver/TalkBack check.
- The draft is saved to this browser tab's `sessionStorage` only (bank details, OTP and signature strokes excluded). It does not survive closing the tab.
- Copy is English only. Review times, "about ten minutes", and what a reviewer asks for are illustrative wording, not policy.
- Timeline states on screen 7 are static illustrations.
