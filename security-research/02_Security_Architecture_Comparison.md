# Security architecture comparison and production blueprint

Retain one Supabase Auth identity and one PostgreSQL authorization/data layer per environment. Continue bounded catalog reads through the Data API. Use same-origin server routes for seller/admin sessions and operations with private data. Keep atomic state changes in narrowly scoped Postgres commands. Use one small payment integration service with a constrained worker role. Add queues through a transactional outbox when work must survive retries.

```mermaid
flowchart LR
  subgraph Clients
    C[Flutter customer]
    S[Seller browser]
    D[Rider app]
    A[Support and admin browser]
  end
  subgraph PublicEdge[Public edge]
    G[Gateway and rate limits]
    W[Same-origin portal server]
    U[Supabase Auth]
    R[Catalog and scoped RPC]
    H[Payment webhook ingress]
  end
  subgraph Trusted[Trusted services]
    Q[Order and marketplace commands]
    J[Payment and outbox workers]
    P[(Postgres and private schemas)]
    F[Private object storage]
    L[Redacted security telemetry]
  end
  X[Cashfree]
  C --> G
  D --> G
  S --> W
  A --> W
  W --> U
  G --> U
  G --> R
  W --> Q
  R --> Q
  R --> P
  Q --> P
  Q --> F
  P --> J
  J --> X
  X --> H
  H --> J
  Q --> L
  J --> L
```

| Decision | Options and trade-off | MYOON selection and acceptance evidence |
| --- | --- | --- |
| Access architecture | Direct client RPC minimizes hops and can work for a strict owner model. Routing everything through an API offers consistent telemetry and quotas but duplicates catalog ingress and policies. | Direct bounded catalog reads and customer-scoped RPC under RLS. Put sensitive commands and portal session handling behind first-party routes. Close any parallel path that would bypass required risk checks. Verify both direct and proxied grants. |
| Merchant boundaries | Database per tenant increases isolation and operations cost. Shared tables with a store key require rigorous policies. | Shared tables with live store membership, capability checks, composite tenant/resource relationships, immutable owners, and per-actor projections. Enforce in DB because multiple clients share records. |
| Portal identity | Browser-held tokens reduce server work but are accessible to injected scripts. Same-origin server sessions require deployment and session management. | Use same-origin session handling with opaque HttpOnly, Secure cookies and CSRF defenses. Keep the seller SPA UI and repository interfaces. Admin gets a separate origin, enrollment policy, and step-up. |
| Privileged database work | Direct superuser/secret role is easy to wire and expands blast radius. Per-service credentials increase configuration but narrow access. | Scoped workloads call only their commands. Use invoker by default, private definer functions only for necessary cross-table transitions. Set empty search path and qualify names. |
| Payments | Client callback gives fast UX. Provider callback confirms the gateway event, and a server lookup provides authoritative status and amount under an authenticated integration. | Treat client completion as a refresh signal. Use raw-byte HMAC, durable event intake, authenticated lookup and transactional reconciliation. Retries converge on the same order and ledger state. |
| Stock | Holding a transaction open across checkout prevents progress elsewhere. Expiring reservations require cleanup and deterministic ordering. | Reserve by variant in an atomic DB transaction with expiry. Commit or release in a separate payment/expiry transaction. Lock inventory in a stable order. |
| Payouts | Immediate mutable bank details simplify setup. Provider-tokenized, approved beneficiaries introduce review time and reduce exposure. | Use provider references and masked summaries. Step-up, verify, hold and independently approve changes. Keep an append-only financial ledger and report historical adjustments explicitly. |
| Mobile trust | Blanket root blocking produces false positives; pure client checks can be removed. | Assert user authorization server-side. Evaluate attestation in observation mode first, then apply limited step-up policies to risky actions. Protect native session material and signed releases. |
| Delivery proof | GPS alone proves approximate location; a code alone is vulnerable to social engineering and reuse. | Require active assignment and lawful transition, short-lived single-use confirmation plus COD attestation when applicable. Allow a reviewed exception path with case and audit. |
| Edge and operations | Dedicated service fleet offers separate scaling at operational cost. Managed hosting and a small worker footprint fit the current team. | TLS edge, bounded requests, per-operation quotas, explicitly exposed DB schemas, environment isolation, secrets manager, redacted logs and tested restore. Use the [release checklist](14_Production_Security_Checklist.md) as acceptance evidence. |

Diagrams for [login](04_Authentication_and_Authorization.md), [seller and delivery](08_Seller_Website_Security.md), and [purchase](09_Payment_and_Business_Logic_Security.md) define command-level trust and failure handling.
