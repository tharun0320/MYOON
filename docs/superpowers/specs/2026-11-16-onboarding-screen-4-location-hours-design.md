# Seller onboarding Screen 4 — Location and business hours (design note)

Status: owner brief of 2026-11-16. Built at `/onboarding/location`. Awaiting visual approval.

## Intent

Step 4 of 7: where the store is and when it is open. Same frame, card, inputs, section dividers and footer as the approved Screens 2–3 (shared `OnboardingFrame`).

## What exists (inspected)

- Application contract (`seller-application.ts`): `addressLine1` (≤200), `addressLine2` (≤200), `city` (≤100), `stateCode` (GST state list), `postalCode` (`^[1-9][0-9]{5}$`). Draft rule: the combined address (`formatStoreAddress`) must be ≤240 characters. Submit rule: for a GST-registered business the GSTIN's state code must equal `stateCode`. No landmark, district, country, coordinates, pickup or hours.
- Store contract (`store-management.ts`): `StoreHour` = `{ isoWeekday, opensAt, closesAt }`, one row per interval; `closesAt < opensAt` means the interval runs past midnight (overnight is supported); equal times are refused; `validateWeeklyHours` checks format, equal times and overlaps across days. Exceptions (`StoreHourException`) exist for approved stores and are managed in Store Settings. Stores have a single `address` string and a `locationVerified` flag set by MYOON; no coordinates.
- "Pickup" in orders means a delivery rider collecting at the store ("Ready for pickup", handover). Customer self-pickup does not exist anywhere.
- No map library or provider.

## What is collected and where it goes

| Field | Saved to |
|---|---|
| Address line 1, Address line 2 (optional), City / Town, State, PIN code | application (existing fields, existing limits and rules) |
| Landmark (optional, ≤100) | PROPOSED store-location port |
| Weekly hours | PROPOSED store-location port, as contract `StoreHour[]` validated with `validateWeeklyHours` |
| Country | not stored: shown read-only as India (the only supported market) |
| District | not collected: no field exists anywhere |
| Map pin / coordinates | not collected: no provider, no contract field; precise coordinates are not stored anywhere |

## PROPOSED store-location port (not deployed)

`seller_portal/src/features/onboarding/domain/store-location-repository.ts`: `get()` / `save({ landmark, weeklyHours })`. Fixture adapter keeps it in tab memory; every other build refuses (`not_configured`). A real implementation would copy the hours to `store_hours` when the store is created at approval.

## Behaviour

- Required: address line 1, city, state, PIN code (the contract's submit-required address fields). PIN pattern and the 240-character combined limit are checked on the screen with the contract's own rules.
- The GSTIN state rule is not enforced here; when the chosen state differs from a GST-registered GSTIN's state, a quiet hint says MYOON checks this at submission.
- Location: an honest empty state ("Map pinning is not available yet …") with a disabled "Confirm location" button explained by its description. No fake map, no invented coordinates, no claim of verification.
- Hours: seven aligned rows (day, Open switch, opens, closes). Closed hides the times but keeps them. Open days need both times; equal times are refused; a closing time earlier than the opening time is accepted and labelled "Closes next day"; overlaps between days are reported per day via `validateWeeklyHours`. "Copy Monday's hours to all open days". No maximum hours invented. One interval per day on this screen (split shifts remain available in Store Settings after approval).
- Footer: "Save and continue" → `/apply` (Screen 5 is not built); "Back" → Screen 3; "You can change these details until you submit your application."
- Screen 3's "Save and continue" now goes to Screen 4 instead of `/apply`.

## Change (owner, 2026-11-16)

Customer pickup is not being implemented. The Pickup options section, its switch, its state and its field in the proposed port were removed; the description is now "Add your store address and business hours." Screen 4 is: Store address, Pin your store location, Business hours, footer. Delivery-partner collection (orders "Ready for pickup", handover) is unrelated and unchanged.
