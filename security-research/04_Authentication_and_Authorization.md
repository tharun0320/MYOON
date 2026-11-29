# Authentication and authorization

[Flutter initialization](../customer_app/lib/main.dart#L12) enables Supabase only with explicit development configuration and a publishable key. The app replaces its Riverpod root on identity changes. [Auth repository](../customer_app/lib/features/auth/data/repositories/supabase_auth_repository.dart) wraps email/password, signup OTP, optionally enabled SMS and Google, password recovery and logout. The debug OTP simulator uses a debug guard. Provider activation, configured redirect allowlists, session limits, MFA, CAPTCHA, OTP rules, identity linking and logs were not verified in hosted Auth. The seller browser currently has a synthetic session or an unavailable repository.

## Workflow A — secure login

```mermaid
sequenceDiagram
  actor User
  participant Client as App or browser server
  participant Auth as Supabase Auth
  participant API as Authorized command
  participant DB as Postgres
  User->>Client: Start sign-in or recovery
  Client->>Auth: Password, verification challenge or OAuth PKCE
  Auth-->>Client: Verified access and refresh session
  Client->>API: Session plus requested action
  API->>Auth: Step-up when assurance is insufficient
  API->>DB: Trusted actor context and scoped command
  DB-->>API: Owner or capability-filtered result
  API-->>Client: Minimal response
  User->>Client: Sign out or revoke device session
  Client->>Auth: Revoke refresh session
  Client->>Client: Clear identity, device storage and caches
```

- The device/provider boundary authenticates the user. The API/DB boundary authorizes the resource and command. Validate issuer, audience, signature, expiry and identity from the provider. Never accept a role or store asserted by a client. Use PKCE with a per-flow verifier and allowlisted callback, and test OAuth/account linking against the intended existing identity.
- Use provider-native OTPs with purpose- and destination-bound challenges, short expiry, one-time consumption, retry ceilings and resend cooldown. Rate-limit by account/destination, IP and a coarse device signal. Use risk-based CAPTCHA, generic recovery messages, and SMS spend alerts. A resend and active verification must have deterministic semantics.
- Use short access-token lifetimes and rotating refresh tokens. Track device/session revocation and purge app state on logout and account switch. For especially sensitive actions check current server-side session state as well as access-token validity and live role membership. Log identifiers that support correlation without storing credentials.
- Require MFA with recent server-verified reauthentication for owner beneficiary changes, team privilege changes, support exports and admin actions. Deploy native provider MFA where supported. Consider passkey-capable identity for privileged staff when supported end to end. Recovery should revoke existing sessions as policy requires, notify the old contact and place a time-bound hold on financial operations. Case-bound identity verification is required for manual recovery.
- Alert on repeated reset/OTP requests, unusual device churn, recovery followed by payout change and denied privileged access. Compare account and network thresholds to baseline, then tune with monitored false positives. [Supabase sessions](https://supabase.com/docs/guides/auth/sessions) · [Auth rate limits](https://supabase.com/docs/guides/auth/rate-limits)

## Target permission matrix

All roles see the public catalog. A capability may be absent until implemented. Administrator functions require scoped staff enrollment and AAL2; financial approval is independent of the person requesting the action.

| Resource / action | Customer | Seller owner | Seller staff | Delivery partner | Support staff | Administrator |
| --- | --- | --- | --- | --- | --- | --- |
| Profile and address book | Own only | Own account | Own account | Own onboarding profile | Case-bound masked | Investigative access via case and audit |
| Catalog, store and inventory writes | — | Own store | Own store, catalog/stock capability | — | — | Moderation capability only |
| Order read | Own full snapshot | Own store, fulfillment projection | Own store, fulfillment projection | Active assignment, delivery projection | Case-bound masked | Scoped review and audit |
| Fulfill / cancel / returns | Own eligible request | Own store, allowed transitions | Fulfill with permission; cancellation review by delegated manager | Assigned transitions only | Open case or recommend | Approved exception capability |
| Refund | Own status or request | Store-scoped request and status | Scoped read only if delegated | — | Create reviewed case | Finance approves; worker executes |
| Seller documents and bank | — | Submit own, masked read, recent MFA | — unless explicit document capability | — | Masked case status | Designated verifier / finance approval |
| Payouts and settlements | — | Read own balances and statements | Scoped reporting only if delegated | Own COD receipt if applicable | Case-bound masked | Finance review or hold; worker submits |
| Staff invitations and roles | — | Own store; no platform roles | — unless specifically delegated | — | — | Approve platform staff changes with independent review |
| Live locations and proof | Approximate current delivery; own code | Handover only | Own store handover permission | Publish own location; current drop-off and proof | Case-bound coarse view | Restricted dispatch or exception review |
| Service keys, raw payment events | — | — | — | — | — | Separate operational identity with approval and access log |

The proposed SQL currently has broader staff and admin predicates. The matrix is the acceptance target. [MY-003 and MY-004](11_Vulnerability_Findings.md)
