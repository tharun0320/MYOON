# Edit Profile — 28 October 2026

## Source and design adaptation
WN_UI has no dedicated Edit Profile screen or avatar-edit interaction. A source
search found only toast callbacks in `src/screens/AccountScreen.jsx` for Edit
Profile and Manage Profile. This implementation therefore follows that actual
Account design: purple circular avatar with white/lavender ring, navy heading,
muted helper text, Plus Jakarta Sans and white/soft lavender surfaces. Rounded
16 dp labeled fields and purple focus/button styling follow current Checkout
form conventions. This is a documented native form composition, not a claim
that a standalone WN_UI editor exists. WN_UI was not modified.

## Files and state
`lib/features/account/presentation/screens/edit_profile_screen.dart` reads the
existing accountProfileProvider/AuthRepository projection and AuthUser model.
It owns route-local text controllers and a last-kept draft baseline, not another
profile/session provider or repository. No user records are created. Drafts are
discarded when leaving; reopening starts from the actual supplied profile.

Full name is editable; blank, over-100-character and control-character names
are rejected. Email and phone show supplied identity or Not supplied and remain
read-only until a future verification flow exists. Name edits never change
authenticated user data. Keep preview draft validates and marks the local draft
clean, with explicit feedback that no account was updated. Unchanged drafts
cannot be saved. Dirty Back/Cancel/system Back asks Discard or Keep editing.

Avatar uses supplied photo with a safe user-icon fallback. WN_UI offers no photo
editor and this project has no image picker; no upload or selection package was
added. The form explicitly explains photo editing is unavailable. No permission
request, cancellation callback or upload success is fabricated.

## Navigation and scope
`/account/edit-profile` is a root overlay protected by the existing release
shopping guard. Account's Edit Profile and Manage Profile callbacks open it;
its layout is unchanged. Back returns to the mounted Account with existing
scroll/tab state. Other routes, business state and locked components are intact.
New widget tests cover navigation, supplied/missing fields, read-only contacts,
validation, local save, unsaved dismissal and narrow keyboard/large-text layouts.
The prior Account unavailable-action tests now exclude the implemented editor.

## Verification
Formatting and Flutter analysis passed. All 469 Flutter tests passed, including
six new editor tests. The new responsive tests open the editor before applying
larger text so they test the editor rather than the inherited Account bottom-bar
limitation. Existing unfinished-action tests retain their other coverage.
Only the router and Account callback file changed among existing library files;
the checkpoint hash audit is in artifacts/edit_profile_changed_existing_lib.txt.
Pixel captures and device results are recorded in the current handoff.
The final Pixel 8 journey passed (edit_profile_emulator_final.log). Screenshots
in docs/screenshots/edit_profile show the normal form, keyboard, unsaved-changes
dialog and 2x text. Captures were inspected for source-consistent styling,
wrapping and truthful preview boundaries. Earlier keyboard-reentry test attempts
were corrected to wait for native focus and assert changed input before Back.
Logs use `artifacts/edit_profile_*`; device journey is
`integration_test/edit_profile_test.dart` with `test_driver/edit_profile_driver.dart`.
Checkpoint source copies and library hashes are in `backups/edit_profile_before`.

Future integration requires a separately approved profile-update repository
contract, authenticated ownership, conflict handling, durable persistence and
email/phone verification; photo selection/storage/privacy also needs its own
approved contract. No such service is connected here.
