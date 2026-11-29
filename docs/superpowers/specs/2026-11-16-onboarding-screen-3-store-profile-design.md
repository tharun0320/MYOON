# Seller onboarding Screen 3 — Store profile (design note)

Status: owner brief of 2026-11-16. Built at `/onboarding/store`. Awaiting visual approval.

## Intent

Step 3 of the seven-screen onboarding: the customer-facing store identity. A natural continuation of the approved Screen 2 — same header, seven-step rail (steps 1–2 done, 3 current), "Step 3 of 7" segments, one wide card, same inputs, divider-with-accent sections and footer.

## What is collected, and where it goes

| Field | Saved to | Notes |
|---|---|---|
| Store name | application `storeName` (contract, ≤120) | Customer-facing; need not match Screen 2's legal name. |
| Store owner name | application `contactName` (contract, ≤100) | The contract field is "the person MYOON should contact"; Screen 3 labels it as the owner. No identity checks are invented. |
| Business type | application `businessType` (contract enum: sole proprietorship, partnership, LLP, private limited, other) | Same labels as `/apply`. |
| What will you sell? | **PROPOSED** store-profile port | No general category taxonomy exists. The contract's `fashionGroups` is fashion-only (womenswear … accessories), so it is not used; `/apply` still asks for it. |
| Store logo | **PROPOSED** store-profile port | The contract has only placeholder `logoTone` / `coverTone`; no upload or storage exists. |
| Storefront photo | **PROPOSED** store-profile port | Separate field, separate control, separate state from the logo. |

Application fields save through the existing `applications.save` (strict schema, revision check); only these three fields change. Nothing is invented for any other field.

## PROPOSED store-profile port (not deployed)

`seller_portal/src/features/onboarding/domain/store-profile-repository.ts`: `get()` returns chosen category ids and the two images (`{ url, fileName }`); `save()` takes the category ids and, per image, a new file, "keep", or "remove". Marked PROPOSED / NOT DEPLOYED like Screen 1's registration and Screen 2's tax-identity ports.

- Category list `STORE_CATEGORIES` (12 broad marketplace groups, including the brief's six examples) is itself a proposal for the owner to approve or replace with an official taxonomy.
- Image rules (proposed, no existing product rule found): JPEG, PNG or WebP; up to 5 MB each. Checked on the screen and again by the port.
- Fixture adapter: keeps everything in this tab's memory; images are held as Blobs with object URLs it creates once and revokes when replaced or removed. A reload forgets them. Nothing is uploaded.
- Every other build refuses (`not_configured`). In a release build the two upload boxes say uploads are not available yet and offer no file picker, so nothing is ever claimed as saved.
- A real implementation needs: a storage bucket with per-store write rules, image-reference fields on the application (or a separate store-media table), virus/format checks, size limits, and moderation — all owner decisions.

## Behaviour

- Required here: store name, owner name, business type, at least one category. Images optional (no existing rule requires them).
- "Save and continue" validates, saves the application fields, then the categories and images, then goes to `/apply` (the older form still collects description, contact, address and fashion groups). It never goes to an unbuilt Screen 4.
- "Back" returns to Screen 2.
- Footer note: "You can change these details until you submit your application." — the actual editing policy; "You can update your store details later" is not promised.
- Screen 2's "Save and continue" now continues to Screen 3 instead of `/apply`; nothing else on Screen 2 changes.
- A locked (submitted or decided) application shows the same notice as Screen 2.

## Shared frame

Screen 2's header, step rail, progress and field wrapper move unchanged into `OnboardingFrame.tsx`, parameterised by the current step, so both screens render the same components. Screen 3 reuses `business-tax.css`; only the category picker and upload boxes get new styles (`store-profile.css`).
