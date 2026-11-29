# Shopping Location Selection — WN_UI implementation

## Source and design
Read-only WN_UI src/screens/LocationSetupScreen.jsx plus PageHeader.jsx and
SecondaryButton.jsx. Ported white surface, 80dp lavender navigation hero,
22dp heading, manual rows with orange pins, 12dp corners, purple selected border
and check, lavender 14dp confirmation action. Uses the existing Plus Jakarta Sans
app typography. Native Back/cancel and scrolling improve mobile usability.
Replaced simulated GPS success and New York presets with an explicit preview
notice and isolated, labeled Chennai development choices. No GPS button implying
permission or functionality. Screenshots manually compared with the source.

## State and contracts
Reuses locationControllerProvider/LocationState/LocationModel. Starts in
LocationInitial; Home already supports Set shopping location and New Arrivals.
Selection persists across routes/tabs for the app session, not restart or account
sync. Selector draft changes commit only on confirmation; Back discards draft.
Browse without a location clears selection. Saved delivery addresses and Checkout
are untouched. No additional location service or persistence package was added.

shoppingAreaOptionsProvider is a simple synchronous options source. Debug-only
T. Nagar, Anna Nagar and Adyar fixtures have no coordinates; every label includes
Preview. An empty source gives unavailable feedback and browsing fallback.
Release supplies no development choices and retains the existing preview route
guard. LocationModel now permits absent coordinates and records preview origin;
JSON/equality retain it. hasCoordinates validates a complete finite pair within
bounds and excludes preview data. Existing Home/Search/Nearby Stores geographic
request contracts receive null coordinates for area-only/preview selection,
while preserving valid supplied-coordinate support. No new serviceability,
radius or distance calculation is inferred. Existing sample catalog distances
are unchanged and are not verified for the chosen area.

## Files
New: lib/features/location/data/shopping_area_options.dart and
presentation/shopping_location_screen.dart. Existing edits: location model and
controller initial state; HomeHeader tap; GoRouter and release guard; existing
Home, Search and Nearby Stores coordinate extraction. Locked cards, screens'
visual layouts, delivery addresses, Cart and Checkout are unchanged.
Checkpoint: backups/location_before with source copies and existing lib hashes.

## Tests and evidence
New test/features/location/shopping_location_test.dart covers initial state,
preview coordinate boundary, JSON, Home entry, select/change/cancel/reset,
selection through Search/Categories/nearby routes and unavailable data with
320dp 1x/2x/3x layout. Existing Home/nearby expectations now assert the truthful
unselected startup rather than an automatically selected T. Nagar. Existing
nearby coordinate-change tests still exercise supplied valid coordinates.
Android integration_test/shopping_location_test.dart and matching driver capture
initial, selected and returned Home views. Logs: artifacts/location_*.
Final check results are in [current handoff](ai/HANDOFF.md).

[Initial selector](screenshots/shopping_location/01_location_selector.png) ·
[Selected area](screenshots/shopping_location/02_selected_preview_area.png) ·
[Home selection](screenshots/shopping_location/03_home_selection.png).

## Future requirements
Approved production Chennai areas, stable geographic IDs, supplied coordinates,
coverage data and geographic repository implementation are future work. Device
GPS/geocoding/maps/permissions require separate authorization. No coverage claims,
address mutation, backend integration or real location detection were added.
Stop for owner visual approval.

Final verification: analysis clean; all **498 tests passed**; Pixel 8 Android journey
passed. Existing library delta was checked against checkpoint hashes. All three
captures were inspected. Normal app rebuilt after tests; no initial selection.
