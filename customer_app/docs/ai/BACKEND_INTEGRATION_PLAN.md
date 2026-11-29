# Backend integration plan — planning only
No backend package or connection is added by this system. This page records approved business constraints and unresolved integration choices; it does not select a backend.

## Current boundaries
PreviewHomeRepository supplies shared fixtures; Search/Store/Product adapters reuse that catalog. AuthRepository is disconnected. Wishlist/cart are local memory. Checkout exposes capabilities, a draft and nullable quote data. OrdersRepository returns no real orders; isolated WN_UI fixtures are opt-in debug records. Account is a read-only projection of AuthRepository.

AppConfig has an API_BASE_URL default, but that string is not an implemented HTTP integration. Node.js, PostgreSQL/PostGIS, Prisma, Supabase and Firebase Auth are historical candidates, not current dependencies or an approved combined stack.

## Required future contracts
| Domain | Requirement before connecting UI |
|---|---|
| Auth/profile | Agree provider, session refresh/expiry, signout errors, authenticated user/profile ownership and safe preview transition |
| Catalog/stores | Stable IDs, store relations, geographic query/provenance, pagination, available facets, integer currency values |
| Variants/inventory | Stable variant IDs, authoritative eligibility/stock, concurrency and reservation/expiry policy |
| Cart | Per-user per-store persistence, guest merge policy, selected variants and price-change handling |
| Checkout quotes | Store/subtotal binding, fulfillment eligibility, complete charges/discounts/taxes, currency, expiry and address/service coverage |
| Order creation | Idempotency, server validation, immutable product/price/address snapshots and order ownership |
| Payments | Provider choice, online/COD eligibility, server/webhook confirmation, retries and refunds; no client success inference |
| Orders/history | Immutable historical snapshots, explicit payment status, authorized list/detail, missing/deleted records |
| Delivery/tracking | Managed rider assignment, supplied event times, ETA provenance, permission/privacy and freshness; no synthetic positions |
| Errors | Typed unavailable/unauthorized/not-found/conflict/retry states, cancellation and safe user messaging |

Approve service selection, schemas, security model, migration plan and test environment separately. Replace repository implementations behind existing providers, preserve locked UI and current local decisions, and test auth/session boundaries, idempotency, mixed-store rejection, price changes, expired quotes and payment reconciliation. Provider-specific row security and API design remain unverified proposals until the stack is chosen.

## Current new-project authentication scope
The owner now selected Supabase Auth/PostgreSQL, Storage later. Local auth SDK
foundation is authorized and added. Earlier candidate-provider/disconnected-only
statements above describe historical shopping-backend work, not permission to
use an old Supabase/Firebase/Prisma project. New remote resources and schema remain
approval gated. See [foundation](../SUPABASE_AUTH_FOUNDATION.md).
