# Saved Addresses — 28 October 2026

## Source and visual scope
Read-only WN_UI sources inspected: AccountScreen.jsx, LocationSetupScreen.jsx,
CheckoutScreen.jsx, and their existing button/icon patterns. No saved-address
manager or add/edit form exists in WN_UI. Location Setup selects a shopping
neighborhood and includes mock GPS behavior; it is not a customer address book.
No map, presets, GPS or geocoding behavior was copied.

The new native manager follows Account's white rounded cards, Plus Jakarta Sans,
navy text, purple actions and orange pin. Selection/default borders follow the
purple treatment in Location Setup. The form uses current Checkout's 16 dp
rounded labeled fields, padding and purple focus. Account's layout is unchanged;
only Delivery Locations now opens this feature. No unrelated screen is redesigned.

## Model, validation and storage
The existing Checkout DeliveryAddress is reused without a parallel address model
or validator. All six fields use its errors map: required recipient, street,
city and state; Indian-format 10-digit mobile starting 6–9; exactly six PIN digits.
These are syntax checks, not postal/service verification. The existing line1
holds house/building/street/area together. Landmark is not a supplied model field
and was not added incidentally. Home/Work/Other is saved-entry metadata.

SavedAddress wraps DeliveryAddress with a stable session ID and AddressType.
AddressBook has immutable entries and one default ID. AddressRepository is a
future-adapter contract; MemoryAddressRepository starts empty and stores only
session data. IDs increase and are never reused within a repository instance.
Editing preserves ID/order; changing default never changes address data. First
entry becomes default. Deleting the default promotes the earliest remaining
entry; deleting the last entry clears default. Invalid/missing-ID edits fail
without changing other records. Provider operations run serially.

addressBookProvider is the only feature-state projection over that repository.
It is not auto-disposed on navigation; a new application/provider container starts
empty. No disk package, online account sync or seeded personal data is added.
The UI explicitly labels the session lifetime and lack of verification. Future
authenticated integration must bind repository data to the actual user and
define guest/session migration, ownership, persistence and error behavior.

## Forms and actions
Add/edit use controller-owned drafts and the existing validation. Save updates
the session repository and returns to the list. Back/Cancel with changes asks
before discarding; writes disable form actions. Loading/error/retry and missing
edit IDs are explicit states. Delete requires confirmation. Lists and forms
scroll and wrap for long addresses, keyboard and large text.

## Routes and Checkout
- /account/addresses: manager from Account's existing Delivery Locations row.
- /account/addresses/new: add form.
- /account/addresses/:id/edit: edit form with the actual stored entry.
- /account/addresses?select=1: chooser returning a typed DeliveryAddress snapshot.

Checkout shows Choose Saved Address only for Home Delivery. It pushes the chooser
and applies only the explicit return value through chooseSavedAddress. That
method rejects pickup or invalid addresses and updates only the address and
field-refresh revision. Boutique ID, cart lines/quantities, fulfillment and
payment remain unchanged. Cancel returns no value. Defaults are not applied
automatically; editing/deleting a saved record does not mutate a previously
selected Checkout snapshot. A revision key refreshes Checkout's existing field
controllers only after a saved-address selection, never on ordinary keystrokes.
Store Pickup has no chooser and still requires no customer delivery address.

## Files and evidence
New files: lib/features/addresses/domain/saved_address.dart,
data/address_repository.dart, presentation/address_provider.dart and
presentation/address_screens.dart. Minimal integrations: app/routes.dart,
Account callbacks, Checkout screen and checkout_draft_provider.dart.
Existing Account tests retain other menu assertions and remove only the newly
implemented Delivery Locations action from their coming-soon lists.

Tests: test/features/addresses/saved_addresses_test.dart; device journey and
driver in integration_test/saved_addresses_test.dart and
test_driver/saved_addresses_driver.dart. Test/device fixtures use clearly named
synthetic preview recipients and format-only phone/address text, never actual
customer records. Captures belong to docs/screenshots/saved_addresses.

Checkpoint: backups/saved_addresses_before; verification logs use
artifacts/saved_addresses_*. Final check results and visual-review status are in
docs/ai/HANDOFF.md. No Notifications, Settings or other feature is started.

Formatting passed; Flutter analysis found no issues; all 478 Flutter tests
passed, preserving the prior 469-test suite and adding nine address tests.
Tests cover repository lifecycle/IDs, independent edits, deterministic defaults,
deletion, shared validation, session boundaries, serialized writes, Checkout
selection/pickup rejection and 320 dp long-address/keyboard layouts at 1x/2x/3x.
The four existing library files changed are limited to the router, Account row
callback, Checkout's chooser/field-refresh key and its draft selection contract.
The checkpoint hash delta is artifacts/saved_addresses_changed_existing_lib.txt.

Pixel 8 / emulator-5554 integration passed after the final brand-token styling
refinement. Device screenshots cover empty state, add, edit, first default,
multiple entries with the changed default, and Checkout with the selected address.
The journey asserts payment and two store carts are unchanged. The initial
device attempt missed a lazily built Checkout action; explicit list scrolling
fixed the test, and the final run passed. Images were visually reviewed against
the inspected WN_UI/Account/Checkout conventions. No standalone WN_UI address
manager exists to claim an exact page match. Owner visual approval is pending.
