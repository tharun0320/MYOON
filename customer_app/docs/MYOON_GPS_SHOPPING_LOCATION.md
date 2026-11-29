# MYOON Customer App — Foreground GPS Shopping Location

12 November 2026 (Claude). Pixel 8 emulator (`emulator-5554`, Android 16) only. The owner's vivo
phone was not touched. No SQL, hosted data or Supabase configuration changed; Orders HOLD,
Place Order and Cashfree untouched. Nothing committed.

## 1. What changed

"Use Current Location" on the existing Shopping Location screen requests **one foreground fix on
demand**. A successful fix becomes the existing `LocationSelected` state, which Home, Search,
Nearby Stores, Nearby Products and Store Details already pass to the live catalog RPCs
(`search_stores`, `search_catalog`, home catalog). No new catalog plumbing was needed.

## 2. Files changed

| File | Change |
|---|---|
| `pubspec.yaml`, `pubspec.lock` | + `geolocator: ^14.1.2` (Baseflow, maintained). Lockfile only *adds* packages (geolocator family, `package_info_plus`, `dbus`, `geoclue`, `gsettings`); no existing version changed |
| `android/app/src/main/AndroidManifest.xml` | + `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION` (no background permission) |
| `ios/Runner/Info.plist` | + `NSLocationWhenInUseUsageDescription` (when-in-use only) |
| `lib/features/location/data/current_location_service.dart` | **new** — platform seam, permission/accuracy/timeout logic, geolocator adapter |
| `lib/features/location/presentation/controllers/current_location_controller.dart` | **new** — request state (locating/failure), applies a fix, failure copy, settings shortcuts |
| `lib/features/location/presentation/controllers/location_controller.dart` | resets the shopping location on any auth identity change (defence in depth) |
| `lib/features/location/presentation/shopping_location_screen.dart` | "Use Current Location" button + progress + failure guidance; privacy note; debug-only "Development preview" note no longer claims "GPS is not connected"; manual area picker shown only when areas exist (debug) |
| `test/features/location/current_location_test.dart` | **new** — 30 tests |
| `test/features/location/shopping_location_test.dart` | two scrolls added (button shifts the list); release-layout test now expects the GPS action instead of "Shopping areas are unavailable" |
| `integration_test/myoon_gps_location_test.dart`, `test_driver/gps_location_driver.dart` | **new** — emulator profile-mode scenarios |

## 3. Permission behaviour

- **No location access at screen open or app start.** The OS prompt appears only after the customer taps "Use Current Location" (tested: zero platform calls before the tap).
- **Foreground only.** The merged release manifest declares `ACCESS_COARSE_LOCATION` and `ACCESS_FINE_LOCATION` only. `ACCESS_BACKGROUND_LOCATION` and `FOREGROUND_SERVICE_LOCATION` are absent. geolocator's bundled `GeolocatorLocationService` stays (the plugin binds it even for one-off fixes: removing it broke every fix on the emulator), but it cannot run in the background without those permissions and no code starts background tracking.
- Order: location services off → message + "Open Location Settings" (no prompt). Not asked → one OS prompt. Denied → message, browsing continues. Permanently denied → message + "Open App Settings" (no repeat prompt).
- **Approximate** grant is accepted and labelled "Approximate current location"; precise is "Current location".
- On Android the fix uses the platform `LocationManager` (`forceLocationManager: true`). Found on the emulator: the default Google Play services path shows a second "Location Accuracy" dialog while geolocator's time limit keeps running, so slow customers got false timeouts. The platform path has no such dialog.
- **Timeout:** 15 s live request. Then the OS's last fix is accepted only if ≤ 2 min old (≤ 15 min for approximate-only, which Android rate-limits); otherwise "could not be found in time". Fixes with accuracy worse than 10 km, out-of-range or (0,0) coordinates are rejected.
- A failure never clears an existing shopping location; with none, browsing continues in recommended order.

## 4. Privacy

- Coordinates are rounded to 3 decimals (~110 m) before use.
- Kept in memory only (`locationControllerProvider`); never written to Supabase tables, device storage or the delivery address. They are sent only as the existing `p_lat`/`p_lng` query parameters of the read-only catalog RPCs.
- Reset on logout and on account switch: the configured app recreates the root `ProviderScope` per identity, and `LocationController` now also resets on any auth identity change (unit-tested).
- Shopping location remains separate from delivery addresses and checkout.

## 5. Distances and catalog sorting (verified)

Distances are computed by the server only when `stores.location_verified` is true (`search_stores` / `search_catalog`, unchanged). Hosted dev: 4 demo stores verified with coordinates; `devfx-store` and `store-stage2-tn` have none.

Emulator, live `search_stores`, fix at T. Nagar (13.042, 80.234):

| Scenario | Nearby Stores order (store: km) |
|---|---|
| Granted (precise) | store-tnagar-01: 0.02 → store-alwarpet-03: 2.17 → store-nungam-02: 2.41 → store-annanagar-04: 5.42 → devfx-store: — → store-stage2-tn: — |
| Approximate (OS-coarsened 13.045, 80.233) | tnagar 0.37 → nungam 2.21 → alwarpet 2.43 → annanagar 5.07 → devfx — → stage2 — |
| Denied | recommended order, no distances |
| Location services off | recommended order, no distances |

Stores without verified coordinates appear last with no distance; nothing is estimated client-side.

## 6. Verification

Emulator scenarios (profile mode, real `geolocator`, live read-only RPC, OS dialog answered on the emulator by a host helper):

| Scenario | Result |
|---|---|
| Permission granted | PASS |
| Permission denied | PASS (guidance; recommended order) |
| Location services disabled | PASS (guidance + Open Location Settings) |
| Approximate location | PASS |
| Timeout | Unit/widget-tested only: the emulator GNSS keeps reporting its last fix, so a genuine timeout could not be produced on the device |
| No store coordinates | PASS (devfx / stage2 last, no distance) |
| Logout / account switch | unit-tested (identity change → location reset); root scope recreated per identity in `main.dart`. Not exercised on the emulator (no credentials available to the agent) |

## 7. Remaining limitations

1. Signed-in Home / Nearby flows with GPS were verified through screens mounted directly in profile mode, not by signing in to the release APK on the emulator (agent cannot enter credentials).
2. Physical-device GPS (indoor fix time, OEM permission UI) not tested — needs owner permission to use the vivo.
3. Only 4 hosted stores have verified coordinates; distance quality depends on store data.
4. No automatic refresh when the customer moves; they tap the button again.
5. iOS was configured (usage string) but not built or tested.
6. Home's "Nearby Products" title appears whenever a location exists (unchanged behaviour).

## 8. Results

| Check | Result |
|---|---|
| Focused location tests (`test/features/location`) | 36/36 (30 new + 6 existing) |
| Full Flutter suite | **1345/1345** |
| `flutter analyze` | No issues |
| Android release APK (same approved flags; Orders off) | built, 76.2 MB, SHA-256 prefix `743b5e7179c30aff`; merged permissions: INTERNET, ACCESS_COARSE_LOCATION, ACCESS_FINE_LOCATION, ACCESS_NETWORK_STATE (+ AndroidX internal receiver permission) |
| Release APK on emulator | launches to Login; 0 crash-buffer entries; 0 `FATAL EXCEPTION` / `E/flutter` |
| Emulator profile scenarios | granted, approximate, denied, services off: PASS (logs in `artifacts/gps/`) |

Screenshots: `docs/screenshots/myoon_gps_location/`. The `*_03_nearby_stores.png` captures froze
on the loading skeleton frame; the test asserts on the loaded state (6 stores, order above), not on
the image.

Defects found during emulator verification and fixed:
1. Removing geolocator's bound service (an over-hardening attempt) broke every fix; restored.
2. Google Play services' "Location Accuracy" dialog ran inside the 15 s time limit; Android now
   uses the platform LocationManager.
3. Approximate-only grants waited on rate-limited coarse updates; a recent (≤ 15 min) cached
   coarse fix is now used first.

**STOP** for owner review. The owner's phone was not used.
