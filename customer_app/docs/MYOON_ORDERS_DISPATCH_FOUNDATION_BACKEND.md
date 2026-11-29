# MYOON Orders Dispatch Foundation Backend (Sprint B Step 7A)

## 1. Overview & Scope

Sprint B Step 7A implements the **LOCAL-ONLY** dispatch foundation for MYOON customer orders. Following approved seller fulfillment (`placed` → `confirmed` → `packing` → `ready_for_delivery`), orders enter the automated delivery dispatch pipeline.

The dispatch foundation couples **PostGIS geospatial zone boundaries** with **nearest-driver radius matching**, ensuring that delivery offers are dispatched only to active, verified, fresh, online, non-busy riders operating inside serviced zones.

### Strict Stage Boundaries
- **LOCAL-ONLY Development**: Executed and verified in a disposable PostgreSQL 17 container (`public.ecr.aws/supabase/postgres:17.11.0.006`). Zero changes deployed to hosted Supabase.
- **Rider Claiming Deferred**: Real rider claiming and assignment acceptance are intentionally excluded from Step 7A and planned for Step 7B.
- **Frontend & Device Preservation**: Flutter customer screens and vivo physical testing remain untouched. Place Order remains disabled in unconfigured preview mode.

---

## 2. Exact Tables, Indexes & SQL Functions Added

Proposal file: `supabase/proposals/015_dispatch_foundation.sql`

### Tables Added

| Table | Description | Key Columns |
|---|---|---|
| `public.delivery_zones` | PostGIS polygon delivery operating areas | `id`, `zone_code`, `name`, `city`, `boundary` (`extensions.geography(polygon, 4326)`), `center` (`extensions.geography(point, 4326)`), `is_active` |
| `public.delivery_dispatch_config` | Pilot dispatch rule configuration | `id`, `wave1_radius_meters` (3000m), `wave2_radius_meters` (6000m), `offer_ttl_seconds` (30s), `location_freshness_seconds` (60s), `max_riders_per_wave` (5), `max_waves` (2) |
| `public.rider_presence` | Live driver telemetry and GPS heartbeat | `user_id` (PK, FK to `auth.users`), `location` (`extensions.geography(point, 4326)`), `is_online`, `heading`, `speed_mps`, `battery_pct`, `last_seen_at`, `updated_at` |
| `public.delivery_offers` | Targeted rider dispatch offers | `id`, `order_id`, `partner_id`, `wave_number`, `distance_meters`, `status` (`offered`, `accepted`, `rejected`, `expired`), `expires_at`, `created_at` |

### Indexes Added

| Index Name | Table | Type | Purpose |
|---|---|---|---|
| `idx_delivery_zones_boundary` | `public.delivery_zones` | GIST | Spatial index for polygon containment checks (`st_contains`) |
| `idx_delivery_zones_active` | `public.delivery_zones` | B-tree | Fast filtering of active delivery zones |
| `idx_rider_presence_location` | `public.rider_presence` | GIST | Spatial index for nearest-neighbor distance searches (`st_distance`, `st_dwithin`) |
| `idx_rider_presence_online_fresh` | `public.rider_presence` | B-tree | Fast filtering of online riders by `last_seen_at` |
| `idx_delivery_offers_order_wave` | `public.delivery_offers` | B-tree | Order and wave offer lookups |
| `idx_delivery_offers_rider_active` | `public.delivery_offers` | B-tree | Fast rider active offer lookups by `(partner_id, status, expires_at)` |
| `uq_delivery_offers_order_partner_wave` | `public.delivery_offers` | Unique | Enforces at most one offer per rider per wave on an order |

### Functions Added

| Function | Schema / Scope | Security | Description |
|---|---|---|---|
| `update_rider_presence` | `orders_private` | Definer | Validates coordinates (-90..90, -180..180), verifies partner is active & verified, upserts `rider_presence` |
| `create_dispatch_wave` | `orders_private` | Definer | Atomic dispatch: checks store staff authorization, locks order, validates `ready_for_delivery` status and store coordinates, calculates PostGIS distances, excludes stale/offline/busy/out-of-zone riders, creates wave offers, handles wave progression & admin escalation |
| `rider_get_active_offers_owned` | `orders_private` | Definer | Fetches active unexpired offers for `auth.uid()`, with customer phone and street address masked for privacy |
| `rider_update_presence` | `public` | Invoker | Public RPC entrypoint for authenticated riders to submit GPS and telemetry |
| `order_dispatch_create_wave` | `public` | Invoker | Public RPC entrypoint for store staff / admin to dispatch offer waves |
| `rider_get_active_offers` | `public` | Invoker | Public RPC entrypoint for authenticated delivery partners to query incoming offers |

---

## 3. Geospatial Query Design & Evidence

### PostGIS Types and Functions
- Coordinates stored as WGS 84 (`SRID 4326`) using `extensions.geography(point, 4326)` for geodesic calculations in meters.
- Zone boundaries stored as `extensions.geography(polygon, 4326)`.
- Spatial queries utilize:
  - `extensions.st_dwithin(rp.location, v_store_loc, v_radius)`: index-accelerated bounding-box and distance pre-filter.
  - `extensions.st_distance(rp.location, v_store_loc)`: exact geodesic surface distance in meters.
  - `extensions.st_contains(dz.boundary::extensions.geometry, rp.location::extensions.geometry)`: polygon containment for zone boundaries.

### Nearest-5 Ascending Collinear Proof
In local test verification (`supabase/tests/dispatch_foundation_local_only.sql`), the boutique is situated at Panagal Park, T. Nagar (`13.0405 N, 80.2337 E`). Riders are positioned along the meridian with strictly increasing distances:
- **Rider 1**: `13.0450 N` → 498 meters (1st nearest)
- **Rider 2**: `13.0500 N` → 1,051 meters (2nd nearest)
- **Rider 3**: `13.0550 N` → 1,604 meters (3rd nearest)
- **Rider 4**: `13.0600 N` → 2,157 meters (4th nearest)
- **Rider 5**: `13.0650 N` → 2,710 meters (5th nearest)

Wave 1 (3,000m radius, `max_riders_per_wave = 5`) selected exactly Riders 1 through 5 in strict ascending geodesic order:
```json
{
  "status": "OFFERS_DISPATCHED",
  "offers_count": 5,
  "radius_meters": 3000,
  "riders": [
    "d1000000-0000-0000-0000-000000000001",
    "d1000000-0000-0000-0000-000000000002",
    "d1000000-0000-0000-0000-000000000003",
    "d1000000-0000-0000-0000-000000000004",
    "d1000000-0000-0000-0000-000000000005"
  ]
}
```

### Zone-Edge & Distance Exclusion Evidence
- **Distant Rider Exclusion**: Rider 6 at `13.0800 N` (~4,370m) is outside the 3,000m radius and was excluded from Wave 1.
- **Zone Polygon Boundary Exclusion**: Rider Outzone at `13.0300 N` (~1,160m from store) is well within the 3,000m radius, but sits south of the active Central Zone polygon boundary (`13.0350 N`). PostGIS `st_contains` excluded this rider despite their proximity.
- **Wave 2 Radius Expansion**: When Wave 1 expired, Wave 2 expanded the radius to 6,000m. Previously offered riders were filtered, and Rider 6 at 4,370m successfully received the Wave 2 offer.
- **Admin Escalation**: Attempting Wave 3 triggered `ADMIN_ESCALATION_REQUIRED` without infinite retries.

---

## 4. Eligibility & Privacy Contracts

### Candidate Rider Filters
To be included in a dispatch wave, a delivery partner must satisfy **all 7 gates**:
1. `delivery_partners.is_active = true` (partner account in good standing).
2. `delivery_partners.is_verified = true` (documents and onboarding approved).
3. `rider_presence.is_online = true` (rider toggled online).
4. `(now() - rider_presence.last_seen_at) <= 60 seconds` (location freshness threshold).
5. `not exists (delivery_assignments where status = 'assigned')` (rider is not busy on another active delivery).
6. `exists (delivery_zones where is_active = true and st_contains(boundary, location))` (rider inside active zone).
7. `st_dwithin(location, store_location, radius)` (within wave radius).

### Customer Privacy Masking in Offers
When riders query their active offers via `public.rider_get_active_offers()`, customer private details are strictly masked:
- Customer phone number is **suppressed entirely** (`null`).
- Customer address line 1 (street name/house number) is **suppressed**; only boutique pickup name/address, destination city, destination postal code, and estimated distance are exposed.
- Direct contact details (Call/Message) remain unavailable until Step 7B atomic claiming.

---

## 5. RLS Security & Isolation

Row Level Security is enabled on all 4 new tables:
1. `public.delivery_zones`: Authenticated users have read-only access; write access is denied.
2. `public.delivery_dispatch_config`: Authenticated users have read-only access; write access is denied.
3. `public.rider_presence`:
   - Delivery partners can only read and update **their own** presence record (`user_id = auth.uid()`).
   - Customers and other delivery partners cannot read driver GPS positions.
   - Unauthorized presence update attempts fail with `42501` (Forbidden).
4. `public.delivery_offers`:
   - Delivery partners can only view offers directed to them (`partner_id = auth.uid()`).
   - Customers and unrelated riders receive empty results.
   - Customers cannot invoke `order_dispatch_create_wave` (rejected with `42501`).

---

## 6. Local Test Results & Concurrency Evidence

Harness script: `supabase/tests/dispatch_foundation_run_local_only.ps1` executed against a dedicated, disposable PostgreSQL 17 container.

### Execution Log Summary
```
Starting disposable PostgreSQL 17 container: myoon-disp-local-20261110122650...
Applying baseline migrations 001-009...
Applying Checkout Quotes (Proposal 010)...
Applying Orders Foundation (Proposal 011)...
Applying Atomic Order Creation (Proposal 011b)...
Applying Order History & Details (Proposal 012)...
Applying Order Cancellation (Proposal 013)...
Applying Seller Fulfillment (Proposal 014)...
Applying Dispatch Foundation (Proposal 015)...
Running Dispatch Foundation local test suite...
Running Proposal 015 rollback & recovery test...
Re-running Dispatch Foundation test suite after recovery...
Running Seller Fulfillment regression suite...
Running Order Cancellation regression suite...
Running Order History regression suite...
Running Orders Foundation regression suite...
Running Cart regression suite...
Running Address regression suite...
Running Checkout Quotes regression suite...
Running Concurrency Race 1: Two overlapping dispatch requests on the same order...
PASS: Genuine concurrency overlap 1 observed: Worker 2 blocked on Worker 1's lock
PASS: Worker 1 dispatched Wave 1 offers; Worker 2 safely returned WAVE_ALREADY_ACTIVE without duplicating offers
Running Concurrency Race 2: Concurrent Dispatch vs. Customer Cancellation...
PASS: Genuine concurrency overlap 2 observed: Worker 4 blocked on Worker 3's lock
PASS: Worker 3 dispatched Wave 1 offers; Worker 4 unblocked and was properly rejected from cancelling order in ready_for_delivery stage
All local PostgreSQL 17 dispatch foundation checks passed successfully!
Cleaning up disposable container myoon-disp-local-20261110122650...
```

### Genuine Concurrency Race Verification
1. **Race 1: Concurrent Overlapping Dispatch Calls**
   - Two background psql sessions attempted to dispatch Wave 1 on the same order simultaneously.
   - `pg_stat_activity` / `pg_blocking_pids` confirmed Worker 2 was genuinely blocked waiting for Worker 1's row lock on `public.orders`.
   - Worker 1 completed dispatch and created 5 offers.
   - Worker 2 unblocked, checked active offers for the order, and cleanly returned `{"status": "WAVE_ALREADY_ACTIVE"}` without inserting duplicate offers.
2. **Race 2: Concurrent Dispatch vs. Customer Cancellation**
   - Worker 3 initiated dispatch on an order in `ready_for_delivery` with a 2-second lock hold.
   - Worker 4 (customer) attempted `order_cancel`.
   - `pg_stat_activity` / `pg_blocking_pids` confirmed Worker 4 was blocked waiting for Worker 3's lock.
   - Worker 3 completed dispatch.
   - Worker 4 unblocked and was rejected with: `Order is ready or out for delivery and cannot be cancelled by customer`.

### Frontend & Dart Verification
- Flutter Orders unit & widget tests: **133 passed** (0 failures).
- Flutter static analysis (`flutter analyze lib test`): **0 issues found**.
- Project AI system validation (`scripts/ai/Test-AiSystem.ps1`): **All 20 skills and 567 links passed**.

---

## 7. SQLSTATE 40001 Compatibility-Safe Correction Analysis

In Proposals 013 and 014, SQLSTATE `40001` (`serialization_failure`) was used for certain permanent business-rule failures (e.g. attempting to cancel an order in an invalid stage or advancing status with invalid roles).

### Finding
In SQL standards and PostgreSQL client drivers (such as pgx, Npgsql, JDBC, and Supabase client retry wrappers), SQLSTATE `40001` specifically denotes a transient concurrency conflict that should be automatically retried. If a permanent business rule violation raises `40001`, client retry wrappers may re-execute the doomed request in an infinite retry loop until timeout.

### Safe Correction Recommendation
1. For invalid parameters or malformed inputs, use `22023` (`invalid_parameter_value`).
2. For authorization or permission failures, use `42501` (`insufficient_privilege`).
3. For permanent business rule rejections (e.g., status lifecycle violations, cancellation stage lockouts), use `P0001` (`raise_exception`) or `22023`.
4. In Proposal 015, all permanent validation checks use `22023` or `42501`, reserving concurrency lock retry handling for genuine deadlock/serialization conflicts.

---

## 8. Integration Requirements for Step 7B (Atomic Claiming)

Step 7B will implement the rider acceptance RPC (`order_claim_delivery`). The foundation provided in Step 7A establishes the following prerequisites:
1. **At-Most-One Active Assignment**: Multiple outstanding offers may exist across waves, but `public.delivery_assignments` enforces at most one `assigned` record per order.
2. **Atomic Winner Selection**: The claim RPC must execute `SELECT ... FOR UPDATE` on the order and verify `order_status = 'ready_for_delivery'`.
3. **Offer Status Transition**: The winning rider's offer transitions to `accepted`; all competing offers for that order transition to `expired`.
4. **Assignment Creation**: A new record is inserted into `public.delivery_assignments` linking `(order_id, partner_id, 'assigned')`.
5. **Contact Unmasking**: Only after assignment creation does the customer-facing `order_details` RPC reveal `delivery_partner` details with masked phone contact.

---

## 9. Deployment Gates & Remaining Work

- [x] Step 1: Orders Backend Architecture Audit (Done)
- [x] Step 2: Orders Database Foundation (Done)
- [x] Step 3: Atomic COD Order Creation (Done)
- [x] Step 4: Order History & Details APIs (Done)
- [x] Step 5: Order Cancellation Backend (Done)
- [x] Step 6: Seller Fulfillment & Preparation Advancement (Done)
- [x] Step 7A: Delivery Zones & Nearest Driver Dispatch Foundation (Done - Local Only)
- [ ] Step 7B: Delivery Partner Atomic Claiming & Acceptance (Pending Owner Review)
- [ ] Step 8: Delivery Completion, Handover & Cash Collection
- [ ] Step 9: End-to-End Local Verification
- [ ] Hosted Migration Deployment (Blocked until Stage 3 completion and explicit owner authorization)
