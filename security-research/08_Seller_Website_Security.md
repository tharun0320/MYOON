# Seller portal, delivery and staff security

## What the seller code establishes

The seller portal is React/TypeScript/Vite with React Router, TanStack Query and Zod plus a shared contracts workspace. [Bootstrap](../seller_portal/src/app/bootstrap.ts#L10) uses synthetic fixture repositories when explicitly configured, with an unavailable adapter for ordinary production. [Vite configuration](../seller_portal/vite.config.ts) separates fixture artifacts and rejects fixture selection in ordinary builds. [Route guards](../seller_portal/src/app/guards) and fixture permissions model UX. Production vendor authorization must exist independently in the server and database. The root `admin_panel/`, `rider_app/` and `infrastructure/` directories were empty at inspection.

| Surface | Source evidence and rollout requirement |
| --- | --- |
| Browser session, CSRF and CORS | No live seller session or first-party seller API in bootstrap. Use Secure, HttpOnly, host-only cookies, narrow lifetime and rotation. Require CSRF token and same-origin checks for writes. Restrict cross-origin methods and origins, and keep private responses `Cache-Control: no-store`. |
| XSS, framing and navigation | No `dangerouslySetInnerHTML` occurrence in the targeted seller source sweep. This does not establish safe arbitrary URL/media handling. Use normal text rendering, validate image/redirect URLs, apply CSP with tightly scoped scripts, `frame-ancestors 'none'`, `X-Content-Type-Options: nosniff`, HSTS after TLS readiness, and Referrer-Policy. No deploy header config found in the scanned paths. |
| Team invitation | [Pending invite logic](../seller_portal/src/features/team/pending-invite-intent.ts) stores intent in memory and scrubs browser URL but accepts a query token in fixture flow. Keep production tokens one-use, recipient-bound and short-lived. Store digests; deliver URLs with fragment exchange or single-use landing flow, excluding query tokens from edge and analytics logs. |
| Onboarding and private files | [Tax and bank fixtures](../seller_portal/src/fixtures) keep captured values in memory. No real document upload, payout or bank verification path located. Enforce file type/size and object ownership in the upload service; scan quarantined uploads. Store restricted provider references and masked display. |
| Tenant authorization and privacy | Fixture guard and order summaries exclude private delivery fields per the earlier acceptance report. Real authority depends on final per-capability Data API permissions and actor-specific DB projections. See MY-003, MY-004 and MY-005. |
| Recovery and payouts | The live recovery and beneficiary decision path is pending. Require provider-verified recovery, short financial hold, MFA and secondary approval. Audit every status and permission change. |
| Browser cache and telemetry | Clear the query cache and tenant state at sign-out/store switch as needed. Review cache keys, client error reports, service workers and browser history for private values. Confirm the host cannot publish `dist-fixtures/`. |

## Workflow C — secure seller operation

```mermaid
sequenceDiagram
  actor Seller
  participant Web as Seller portal
  participant Auth as Auth and step-up
  participant API as Seller command
  participant DB as Marketplace DB
  participant Log as Audit
  Seller->>Web: Sign in and select store
  Web->>Auth: Verify session
  Seller->>Web: Request price, stock, order or team change
  Web->>API: Request with session and CSRF proof
  API->>DB: Resolve actor and current store capability
  DB->>DB: Check row ownership, version and valid transition
  DB->>Log: Append actor, scope, change and decision
  DB-->>Web: Minimal result and updated version
  opt Beneficiary change
    Web->>Auth: Fresh MFA
    API->>DB: Create pending change and hold payouts
    DB->>Log: Record independent approval and verified reference
  end
```

Trust boundaries are browser/session server, identity/merchant API, and API/database. Abuse scenarios include cross-store reads, owner reassignment, stale invitations, unexpected price jumps and bank redirection. Derive actor server-side, bind store/resource in every write, and use versioned optimistic edits for ordinary product changes. Stock changes require atomic quantity adjustment and history. High-risk price changes may enter moderation. Staff privileges and sensitive bank changes require separate capabilities, step-up and audited approval.

## Workflow D — secure delivery

```mermaid
sequenceDiagram
  participant Dispatch as Dispatch worker
  participant DB as Order and assignment DB
  actor Rider
  actor Seller
  actor Customer
  Dispatch->>DB: Create bounded offers for eligible riders
  Rider->>DB: Claim active offer
  DB-->>Rider: Scoped assignment and delivery projection
  Seller->>DB: Acknowledge parcel handover
  Rider->>DB: Confirm current handover and pickup
  Customer->>DB: Request one-time delivery proof
  Rider->>DB: Confirm delivery with proof and COD amount
  DB->>DB: Check assignment, state and proof, then append receipt
  DB-->>Customer: Confirm delivery
  DB-->>Rider: Retire precise contact and location access
```

Dispatch worker, rider device, merchant and customer are independent actors. Require active verified rider enrollment and atomic claim/transition. Minimize offer addresses, scope precise contact/GPS by current phase, reject stale or reassigned credentials and make proof single-use with short expiry, attempt cap and event deduplication. Log and review suspicious reassignment, impossible travel and duplicated COD outcomes. Prefer a case-bound exception path for lost proof or cash disputes. Keep raw proof secrets, contact data and exact location out of push payloads. Validate the proposed flow against final RLS projections before a rider app is distributed.

For support/admin, use managed staff identity and explicit capabilities. Require a case for cross-user inspection, restricted exports and short sessions. Keep privilege-grant and refund-approval duties separate and audit independently.
