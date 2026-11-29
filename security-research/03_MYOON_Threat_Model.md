# MYOON threat model

Scope includes the observed customer and seller source and the proposed order, delivery and admin systems. Threat ratings are planning estimates for an internet-exposed rollout. Prerequisites describe how risk becomes relevant. C, I and A denote confidentiality, integrity and availability, and F denotes financial impact.

| Boundary | Assets and crossing | Security decision |
| --- | --- | --- |
| Device/browser → identity provider | Credentials, recovery challenges, OAuth code and refresh token | Provider verifies identity. Client protects session material. A verified redirect and session assurance determine continuation. |
| Client → API / Data API | User token, resource IDs, cart and location inputs | Signed identity is a starting point. DB checks ownership and store membership on every relevant operation. |
| Portal → privileged operations | Team grants, bank changes, audit and private documents | Separate write capabilities and approval roles, live revocation and step-up. |
| Gateway → payment intake | Signed event, provider IDs, amount and status | Bound size before cryptography. Authenticate raw bytes, correlate expected resources, verify with provider, deduplicate and reconcile. |
| Workers → database / third parties | Inventory, payouts, tokens and delivery events | Dedicated identity, least privilege, outbox, bounded retries and operator review. |
| CI/deployment → runtime | Release keys, lockfiles, deploy tokens and migrations | Reviewed protected source, pinned installs, verified artifacts and narrow environment credentials. |

| ID / STRIDE | Actor and prerequisite | Impact / likelihood | Observed or proposed control | Gap and mitigation |
| --- | --- | --- | --- | --- |
| T01 Spoofing | Credential thief, leaked password, intercepted recovery channel or stolen phone | High C/I/F / High | SDK sign-in, recovery and debug-gated preview | Require MFA for privileged roles, protect refresh tokens, monitor recovery and revoke sessions on identity change. |
| T02 Elevation / disclosure | Authenticated seller with multiple stores or stale staff grant | Critical C/I / Medium | Stage 3 membership and assignment helpers, portal route guards in fixtures | Enforce live tenant/capability checks in SQL and test staff removal and cross-store denial for every surface. |
| T03 Tampering | Customer submits order inputs or concurrent requests | High I/F / High | SQL-owned quote and request fingerprints, payment reservations proposed | Transactional cart revision, variant stock, coupon redemption limit and idempotency; keep purchase disabled until verified. |
| T04 Tampering / repudiation | Integration replay, delayed delivery, duplicate refund or ambiguous gateway result | Critical F/I / Medium | Proposed lock and duplicate guards, local signature/lookup path | Dedicated worker, provider identity constraints, out-of-order reconciliation and append-only ledger. |
| T05 Elevation | Compromised employee or seller owner with beneficiary change access | Critical F / Medium | Bank UI is fixture-only; roles proposed | Verified beneficiary references, AAL2 and recent auth, independent approval, payout hold and old-channel notification. |
| T06 Disclosure | Rider/customer after reassignment or unrelated order access | High C / Medium | Stage 3 assignment predicates and actor-aware formatting in proposal | Enforce active assignment and expiry for detailed address/location. Restrict history and notification payloads. |
| T07 Tampering / repudiation | Compromised rider, fake completion, COD mismatch or colluding parties | High F/I / Medium | Proposed handover and delivery credential flows | Bind proof to assignment and order, atomic use and attempt cap, independent cash and exception reconciliation. |
| T08 Availability | High request volume, OTP abuse or large payment messages | High A/F / High | Some DB search caps; harness reader unbounded | Apply principal and operation quotas, provider spend alarms, bounded body parser and backpressure. |
| T09 Elevation | Malicious dependency or CI credential compromise | Critical C/I/A / Medium | npm and pub locks; source-controlled build scripts | Protected release and dependency reviews, isolated CI, signed/provenanced artifacts and credential rotation. |
| T10 Disclosure | Logs, source maps, backups or signed URLs expose PII | High C / Medium | Seller bundle scan, some client redaction and scoped orders | Redact at source, protect private uploads, short signed URLs, separate backup access and evidence of expiry. |
| T11 Repudiation | Support account alters order or data without attributable record | High I/C / Medium | Proposed admin memberships and event tables | Require case context, separate permissions and immutable event trail exported to restricted logging. |
| T12 Availability / integrity | Failed migration, restoration or deployment drift | Critical A/I/F / Medium | SQL manifest SHA-256 and emergency rollback artifact | Test semantic rollback and restore, compare hosted role/schema metadata and reconcile all financial ambiguity before resuming writes. |
| T13 Spoofing / abuse | Fraudulent seller uses fake orders or misleading return evidence | High F/I / Medium | Seller fixture moderation and proposed status transition functions | Require real customer-created order and independently reconciled payment/delivery; audit manual credits and detect repeated customer/seller/rider pairings. |

A merchant role is per store. Support access is per case. Rider access is per current assignment. High-impact authorization requires current membership and assurance even if a signed access token remains valid.
