# Production security checklist

Use one checklist per environment and release SHA. Unchecked items need dated evidence and a named responsible owner. Disabling an optional feature is acceptable if the release scope and feature flags prove it is unavailable.

## Identity, devices and portal

- [ ] Approved Android/iOS build identity, namespace and verified app links. Production binaries omit fixture/debug access and use intended backend origin.
- [ ] Verified native secure session storage and migration, refresh/revoke behavior, app cache purge, and device/location permission controls.
- [ ] OAuth provider and callback allowlist, OTP limits and SMS budget alerts, recovery safe from identity enumeration, and recent MFA for privileged actions.
- [ ] Production seller session and API adapter, CSRF and cookie policy, CSP/framing and host TLS headers, private cache policy and fixture build exclusion.
- [ ] Permission matrix enforced by backend/database. Separate support, finance and admin capabilities with case-linked audit and revocation.

## Data, commerce and delivery

- [ ] Hosted schema exposure, effective grants, RLS, function ownership/defaults, Storage bucket and Realtime configuration match release policy. No privileged keys in clients.
- [ ] Two-store policy and private-field projections pass independent acceptance. Sensitive documents have validated uploads, restricted access and expiring links.
- [ ] Server-authoritative quotes, coupon rules, atomic stock and tax, stable ids and safe cancellation/return transitions.
- [ ] Signed webhook ingress, strict gateway identity correlation, amount/currency verification, event dedupe and durable reconciliation under faults.
- [ ] Refunds and settlements reconcile to provider and ledger once; beneficiary changes require MFA, independent approval and hold.
- [ ] Rider enrollment, location minimization, assignment checks, handover and proof expiration, COD receipt and reviewed exceptions.

## Service operations

- [ ] WAF/API operation quotas and body limits, request timeouts and backpressure. Secure headers and approved origins configured on deployed endpoints.
- [ ] Separate environments, work identities and managed secrets. Rotation and drills completed. Production runtime excludes local harness defaults.
- [ ] Reviewed release chain includes lockfile/advisory, secret, artifact and migration checks; protected branches and scoped deployment credentials verified.
- [ ] Restore drill covers DB, Storage and ledger reconciliation. Capture RPO/RTO observed and verify jobs remain paused through recovery review.
- [ ] Operator contacts and playbooks exist. Redacted security events, escalation and reconciliation alarms route to owners.
- [ ] Evidence attached separately for customer, seller, ordering/payment, delivery and admin. Release decision reflects unresolved P0 findings.
