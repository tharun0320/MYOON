# Seller onboarding Screen 5 — Bank and payouts (design note)

Status: owner brief of 2026-11-17. Built at `/onboarding/bank`. Awaiting visual approval.

## Intent

Step 5 of 7: the bank account MYOON will eventually pay out to. Same frame, card, inputs, divider-with-accent section and footer as the approved Screens 2–4. Frontend and fixture stage only: no verification, transfers, payments or payout activation.

## What exists

Nothing. No bank, IFSC, account-number or payout field exists in `@myoon/contracts`, the seller portal or any SQL. So no field is saved to the application; everything goes to a new PROPOSED port.

## Fields

| Field | Rule (proposed; no existing rule found) |
|---|---|
| Account holder name | required, 1–100 characters; not copied from any other screen; may be a business name |
| Bank account number | required, 9–18 digits (the range Indian banks use); spaces and other characters are stripped as typed |
| Confirm bank account number | required, must equal the account number ("Account numbers do not match."); paste is allowed (final polish, 2026-11-17); never filled automatically |
| IFSC code | required, uppercased as typed, `^[A-Z]{4}0[A-Z0-9]{6}$`; no branch lookup |

Below the fields, one quiet line with an info icon: "Your bank details will be verified before payouts are enabled." No "Verified", no "Pending", no bank or branch names.

## PROPOSED BankDetailsRepository (not deployed)

`seller_portal/src/features/onboarding/domain/bank-details-repository.ts`: `get()` returns the holder name, the IFSC and a **masked** account number only; `save()` takes the full number (or `null` to keep the saved one). Marked PROPOSED / NOT DEPLOYED.

- Fixture adapter: memory only (never browser storage); accepts only synthetic details — an IFSC whose bank code is `ZZZZ` (not assigned to any Indian bank) and an account number starting `000000`. Anything else is refused with a message never to enter real details.
- Every other build refuses (`not_configured`); the screen shows "Bank details cannot be saved in this build yet, so nothing was kept." and stays put.
- The screen does not use React Query mutations for the save (their cache would keep the submitted account number after leaving the page); it calls the port directly and clears the number fields after saving. The query cache holds only the masked view.
- No account number is written to the console, URL, storage, analytics or error messages; errors never repeat the number.
- A fixture-only "Development only: test values" panel lists the synthetic values; it is compiled out of release builds and covered by the bundle scan.

## Navigation

"Save and continue" → `/apply` (Screen 6 is not built). "Back" → Screen 4. Screen 4's "Save and continue" now goes to Screen 5. Footer note: "You can change these details until you submit your application."

## Not implemented (backend requirements for later)

Encrypted storage with access limited to the seller and authorised MYOON staff; masked display everywhere; account verification through an approved provider (e.g. penny-drop or bank-account validation) and real verification states; retention and deletion rules; payout authorisation, change controls (re-verification and cool-down when details change) and audit trails.

## Final polish (2026-11-17)

- Paste is allowed in the confirmation field; the mismatch check and error focus are unchanged.
- Both account-number fields are concealed by default (, , , password-manager ignore hints). A Show/Hide button with an eye icon sits inside each field (44px, keyboard operable, named "Show/Hide bank account number" and "Show/Hide confirmation number"). It changes only the input type, never the value. Browsers may still offer to save the values; that cannot be fully prevented.
- Returning sellers still see only "Saved: •••• 3456"; leaving both fields blank keeps it, and a replacement still needs its confirmation.
