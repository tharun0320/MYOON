# MYOON Seller Portal — Phase 11 Help & Support

**25 November 2026 · Fixture implementation and verification · Awaiting visual approval**

## Phase 11 approval and scope

The pre-edit audit identified support references in existing page copy and routine order cancellation escalation. The owner subsequently approved the portal-local fixture ticket repository, seven-category model, five-state lifecycle, access matrix and exceptional complaint workflow. Phase 11 adds three store-scoped routes, static help, and synthetic tickets with list, detail, create and reply operations. The release repository refuses all four operations with a typed not_configured result. Production support policies and delivery channels remain pending.

## Existing architecture at the pre-edit checkpoint

| Area | Findings | Implication |
| --- | --- | --- |
| Seller routes and navigation | The store route tree and navigation include Analytics and Payments but have no support entry or route. The repository registry and fixture composition have no support port. Release repositories follow the existing `not_configured` pattern. [Routes](../seller_portal/src/app/routes.tsx) · [Navigation](../seller_portal/src/app/layout/nav-items.ts) · [Registry](../seller_portal/src/app/repositories.ts) · [Fixtures](../seller_portal/src/fixtures/index.ts) · [Release adapter](../seller_portal/src/app/not-configured-repositories.ts) | New portal-local routes and a fixture adapter require approval. |
| Current support copy and contacts | Store suspension, product moderation, profile correction and order error messages direct sellers to MYOON support as text. Inspection found no approved Seller Portal support email, phone, hours, contact links or delivery channel. Store profile contact fields are for the boutique. [Store status](../seller_portal/src/shared/lib/labels.ts) · [Product notices](../seller_portal/src/features/products/presentation/CatalogNotices.tsx) · [Store settings](../seller_portal/src/features/store/presentation/StoreConfigOverview.tsx) · [Order error copy](../seller_portal/src/features/orders/presentation/order-labels.ts) | Contact shows a truthful unavailable state until an official channel is verified and approved. Keep existing approved screens intact. |
| Order complaints and reference candidates | Seller order details carry the scoped order reference, lifecycle, latest cancellation request, and status events. Cancellation review supports approve, reject and escalate within that existing flow. It does not represent an exceptional product complaint or generic support case. Local SQL Proposal 013 records cancellation events. Proposal 029 describes distinct seller order read models. [Order contracts](../packages/contracts/src/domain/seller-orders.ts) · [Repository](../seller_portal/src/features/orders/domain/order-repository.ts) · [Cancellation SQL proposal](../customer_app/supabase/proposals/013_order_cancellation.sql) · [Phase 8 deferral](MYOON_SELLER_PHASE8_RETURNS_REFUNDS.md) | Validate an authorized order reference through the existing store scope. Use a separately approved support record for exceptional complaints. Do not repurpose cancellation actions. |
| Account and approval assistance | Seller onboarding can show application status, changes requested and a resulting store when present. Store lifecycle is separate from application lifecycle. The store route requires an active membership, so applicants who have no store cannot use it. [Onboarding status](../seller_portal/src/features/onboarding/presentation/GettingStartedPage.tsx) · [Store scope](../seller_portal/src/app/guards/StoreScope.tsx) · [Store lifecycle](../packages/contracts/src/domain/store.ts) | Propose limited assistance for owners in a known pending, draft or suspended store. Applicant-only assistance needs a separately approved route and tenancy model. |
| Finance and disputes | Phase 9 provides an Owner-only synthetic payment ledger and settlement reads. The Owner can see read-only history for a suspended store. It has no seller dispute resolution operation. Local payment proposals describe order payment and cancellation/refund mechanisms, not generic case management. Financial dispute resolution in Phase 9 policy item 13 is still pending. [Finance access](../seller_portal/src/features/payments/domain/payments-access.ts) · [Finance port](../seller_portal/src/features/payments/domain/payments-repository.ts) · [Local payment proposal](../customer_app/supabase/proposals/021_online_payments_foundation.sql) · [Phase 9 register](MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md) | A proposed finance ticket can store a validated reference and a case narrative. Keep balances, fees, deductions, payment details and bank data out of Support. |
| Authentication and permission foundations | The session guard separates signed-out access. StoreScope resolves an active membership and uses the same unavailable state for unknown and foreign stores. The shared role and lifecycle capability matrix has no support capability. Auth transitions clear the query cache. Finance and Analytics have separate access gates. [Session guard](../seller_portal/src/app/guards/RequireSession.tsx) · [Store scope](../seller_portal/src/app/guards/StoreScope.tsx) · [Shared roles](../packages/contracts/src/domain/roles.ts) · [Session queries](../seller_portal/src/features/auth/session-queries.ts) · [Analytics access](../seller_portal/src/features/analytics/domain/analytics-access.ts) | Reuse session and member resolution and propose an explicit, feature-local permission rule. |
| Notifications and secure evidence | The Seller Portal has no support notification repository. Local SQL 017 and 020 define operational dispatch notification outbox, attempts and recovery, not ticket alerts. The Customer App notification repository is separate. Portal product media can show browser-local previews, and Proposal 028 describes a catalog media pipeline. Neither is a private evidence-attachment system. [Notification SQL](../customer_app/supabase/proposals/017_dispatch_fallback_and_notifications.sql) · [Notification reliability](../customer_app/supabase/proposals/020_orders_security_reliability.sql) · [Customer notifications](../customer_app/lib/features/notifications/notification_repository.dart) · [Catalog media preview](../seller_portal/src/features/products/presentation/ImagesEditor.tsx) · [Proposals 028–030](MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md) | Leave attachments and notifications out of the initial preview. A future backend needs separate privacy and delivery controls. |
| Customer and Admin support | The Customer App already has an Account Help & Support screen with static FAQs and contact-unavailable behavior when the configured email is absent. Its build-time customer email default is empty. It has no ticket intake bridge to the Seller Portal. The local Admin Panel directory has no implementation files. Architecture Proposal 030 describes restricted internal support notes and lookup, separate from a seller-visible conversation. No generic ticket, complaint or grievance table was found in the inspected local SQL. [Customer help](../customer_app/docs/HELP_SUPPORT_WN_UI_IMPLEMENTATION.md) · [Customer configuration](../customer_app/lib/core/config/app_config.dart) · [Admin proposal](MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md) | Define a future case and audience model with both applications. Keep internal notes out of seller responses. Existing customer copy and config do not establish an approved seller channel or SLA. |

### Supported starting points

Approved seller UI patterns, session and store guards, role hints, store lifecycle, order references, fixture finance reference sources and existing onboarding status can inform the design. Ticket creation, replies, case history, lifecycle, grievance handling, evidence storage, permission definitions, real channels and production integration are missing. The preapproval work leaves both application source and business rules unchanged.


## Marketplace and interface research

| Reference | Verified public evidence | Application to the proposed MYOON design |
| --- | --- | --- |
| Amazon Seller Central | Amazon's Seller Central material and staff guidance describe help entry, creating a case and tracking it in the Case Log. The signed-in form and attachment rules were not verified publicly. [Seller Central](https://sell.amazon.com/tools/seller-central) · [Case Log guidance](https://sellercentral.amazon.com/seller-forums/discussions/t/92d585ac-eec1-4598-b7fa-3bfbbed33692) | Keep help discovery and case tracking easy to find. Use a visible reference number once a fixture request is recorded. |
| Flipkart Seller Hub | Flipkart's public seller materials list Seller Support and an official help entry. The signed-in ticket form, payment fields and escalation workflow were not verified. [Seller Hub](https://seller.flipkart.com/sell-online?login=true) · [Help and Support entry](https://seller.flipkart.com/sell-online/help-and-support) | Keep seller operational and financial help discoverable within the same store workspace, with the appropriate permissions. |
| Meesho Supplier Support | Supplier training describes troubleshooting an issue through the Support Tool and raising a ticket if the problem persists. [Meesho support ticket training](https://supplier.int.meeshogcp.in/learning-hub/lessons/how-to-raise-support-ticket-on-supplier-panel) | Offer concise, relevant answers before the request form while keeping a direct request path for authorized sellers. |
| Shopify Help Center | Shopify documents help topics, signed-in Support Inbox tracking, and a separate account login issue form. Its advisor workflow and channel rules belong to Shopify. [Contacting Shopify Support](https://help.shopify.com/en/manual/your-account/contact-shopify-support) | Keep account assistance distinct from store-scoped requests. Preserve the store guard and ask separately about applicants without a store. |
| Myntra Seller Support | Public partner training mentions raising partner support tickets and includes a payment-related example. This establishes a historical public reference. It does not establish current private case fields or service targets. [Myntra Seller University material](https://myntrascmuistatic.myntassets.com/partner-assets/partners/TieringB2C.pdf) | Consider a narrow finance-reference category and an order-linked exceptional complaint category for fashion issues. |
| Stripe Support | Stripe documents Dashboard lists for active and closed cases, replies on active cases, and uploads when requested. [Stripe Support Center](https://support.stripe.com/questions/view-your-support-cases-from-the-dashboard) | Use a clear ticket list and detail, with an explicit audience for sensitive finance cases. Treat private uploads as a future capability. |
| Linear | Linear documents intake triage and linking customer requests to internal work. [Linear Triage](https://linear.app/docs/triage) · [Customer requests](https://linear.app/docs/customer-requests) | Use a concise activity timeline and a controlled handoff to a future support team. Keep internal triage notes and routing out of the seller view. |
| Zendesk | The end-user portal documents submitting, searching and tracking requests, comments, and lifecycle distinctions between solved and closed. Its follow-up behavior depends on its own policies. [Request portal](https://support.zendesk.com/hc/en-us/articles/4408846805530-Submitting-and-tracking-requests-in-the-help-center-Customer-Portal) · [Ticket lifecycle](https://support.zendesk.com/hc/en-us/articles/8263915942938-About-the-ticket-lifecycle-and-ticket-statuses) | Use clear statuses and readable request history. Keep reopening and automatic closure pending. |
| Intercom | Its portal documents organization and creator visibility options, conversation history, and configurable ticket fields. [Customer portal](https://www.intercom.com/help/en/articles/8450754-customer-portal-explained) · [Ticket form options](https://www.intercom.com/help/en/articles/8300310-ticket-form-options) | Set scope explicitly per category and expose only the fields relevant to each request type. |

These sources inform design choices for MYOON. Their operating hours, escalation timings, reopening rules, feature entitlements and remedy policies have not been adopted.

### UI and accessibility references

The requested design skills were not found in the active local skill inventory. Public publisher material was consulted without installing tools or skills. UI/UX Pro Max, Anthropic Frontend Design, Impeccable, Taste Skills and Hallmark informed the single-purpose page hierarchy, use of existing patterns and density review. The Antigravity catalog was consulted as a public reference. [UI/UX Pro Max](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) · [Anthropic Frontend Design](https://github.com/anthropics/skills/blob/main/skills/frontend-design/SKILL.md) · [Impeccable](https://impeccable.style/docs/) · [Taste Skills](https://github.com/Leonxlnx/taste-skill) · [Hallmark](https://github.com/Nutlope/hallmark) · [Antigravity catalog](https://sickn33.github.io/antigravity-awesome-skills/)

Use the existing Inter font, Blueberry Purple, Icy Glaze and Pearl White as the visual baseline, with accessible dark teal for actionable emphasis and status dots paired with text. Use MYOON's existing search, fields, buttons, tables, dialog and navigation patterns. Vercel and W3C guide visible focus, keyboard movement, error summaries, per-field feedback and reflow. Use the existing Playwright/axe setup for browser verification. Local Superpowers brainstorming and verification skills guided the audit. [Vercel interface guidelines](https://vercel.com/design/guidelines) · [W3C form notifications](https://www.w3.org/WAI/tutorials/forms/notifications/) · [WCAG reflow](https://www.w3.org/WAI/WCAG22/Understanding/reflow.html) · [Playwright accessibility checks](https://playwright.dev/docs/accessibility-testing)

## Design options reviewed before approval

| Option | Scope and trade-off |
| --- | --- |
| Static help only | Searchable articles and an unavailable contact state can explain existing workflows without a ticket model. It leaves request tracking, replies and exceptional complaint evidence out of the preview. |
| **Approved · Portal-local fixture help and ticketing** | Static help plus scoped read, create and reply operations on synthetic in-memory tickets. It supports a useful UI and tests authorization without live messages, account exposure or policy automation. It requires owner approval of categories, lifecycle and permission scope. |
| Production support first | Requires customer and admin case workflows, enforceable authorization, approved contacts and policies, and private data infrastructure. It belongs to a separately authorized backend milestone. |

## Screen structure

| Route or area | Content and interaction |
| --- | --- |
| `/s/:storeId/support` | “Help & support” and “Find answers, report issues and get assistance with your MYOON store.” Functional article search, popular topics, help categories, expandable FAQs and a quiet no-results state. Show My support tickets and a direct Create a support request action to eligible sellers. If official channels remain unverified, show a contact-unavailable state. |
| Ticket list | Compact table and stacked mobile cards. Reference, subject, category, authorized related reference, created and last-updated dates, plain-text status and a View ticket action. Support bounded search, category and status filters, latest-updated sorting and pagination. Created and updated labels use the portal date convention. |
| `/s/:storeId/support/new` | Category first. Show a related reference only when applicable and authorized. Require subject and description, plus an order reference for exceptional complaints. Keep draft values through recoverable errors. Prevent duplicate submission. Provide accessible field errors, a summary, a cancel action and a clear fixture disclosure next to submit. |
| `/s/:storeId/support/:ticketId` | The reference, status, original issue, dated conversation and any recorded outcome. Visually label seller, MYOON support and system entries. Show a reply field only for an authorized role, scope and permitted status. |
| Shared shell | Use the existing route guard and shell. Add one Help & Support entry to the authorized desktop menu and mobile More. Keep the established five mobile tabs. Long references must remain readable with enough space or controlled wrapping. |

Help article topics are getting started, approval and account, fulfilment, catalog, inventory and pricing, payments and settlements, team access, and technical help. FAQs explain observed portal behavior and label fixture workflows. Financial policy answers show pending decisions as applicable. Published hours, settlement deadlines, commissions, penalties, delivery guarantees and regular returns eligibility remain subject to separate decisions.


## Implemented fixture model and lifecycle

The types and repository are local to the Seller Portal. Production ports fail closed and fixture writes stay in memory.

| Element | Proposed seller-facing data and behavior |
| --- | --- |
| Help article | Stable ID, category, title, summary and plain-text answer or vetted internal route. Search matches title, category and answer text. Links that depend on a restricted module follow its existing gate. |
| Ticket summary and detail | Opaque ticket ID, readable reference, store ID, category, subject, status, created and updated timestamps, optional permitted reference type and display value. Detail supplies the original description, permitted timeline and support outcome. Requester identity is used privately for permission checks. It is excluded from seller-facing payloads. |
| Timeline | Ordered seller, support and system entries with text and timestamps. Plain text is escaped when displayed. Support responses and outcomes in the preview come from visibly synthetic fixtures. Seller users cannot add support/system entries, change author identity or advance the lifecycle. |
| Read and write port | Portal-local list, detail, create and reply operations. List returns authorized rows and their filtered pagination only. Create starts a synthetic case at Open. Reply appends one seller message to a permitted case and updates the timestamp. Release methods refuse with `not_configured`. |
| Categories | The fixture categories are Orders and fulfilment, Products and inventory, Exceptional order complaint, Payments and settlements, Account and store, Team and permissions, and Technical assistance. Account and store uses distinct validated intake reasons for account/lifecycle assistance and ownership. Each has its own access rule. These categories and reasons are approved for fixture simulation. Production taxonomy remains pending. |
| Related references | Orders and fulfilment accepts an optional order reference. Exceptional complaints require one. Payments and settlements accepts an optional transaction or settlement reference, with an explicit type selector. Other categories omit references. A fixture adapter checks exact values against the active authorized store. A supplied invalid or foreign reference blocks submission with the same error. The adapter returns a yes/no result for finance. An exact authorized order lookup supplies only the internal product and variant labels used to validate the affected line. The ticket projection contains the selected label and permitted reference. |
| Minimal lifecycle | Open, Under review, Awaiting seller response, Resolved and Closed. Authorized sellers can reply in the first three states. Resolved and Closed are read-only in the fixture. New replies preserve the current status. If a case still shows Awaiting seller response, the confirmation says the reply was added and the case status remains pending support review. Support-controlled states and outcomes come from synthetic history. Include a clear state label in the timeline and use generic fixture actor labels. Closure actions, deadlines, reopening, priority and automatic transitions remain pending. |

Fixture persistence is in memory for the current preview instance. A preview notice states that support receives nothing and the data clears on reload. Existing storage and contact services stay outside the flow. Use one submit/reply request ID for each user intent. Scope its idempotency by account, store, operation and ticket where applicable. During a retry, an identical payload with the same request ID returns the same result and a conflicting payload is rejected. The previous retry reuses the request ID until the user changes the intent. Disable repeated submit while pending and append each message atomically.

Validate category and role before looking up a reference, trim and validate bounded subject/message text, preserve input for a recoverable failure, and clear drafts when account or store scope changes. Do not put message text, references typed into search, or drafts in persistent browser storage, URLs, analytics events, telemetry or console logs. Display plain text and prompt testers to use synthetic values. Authoritative validation and redaction are backend requirements.

### Fixture access matrix

Each row assumes a signed-in account with an active membership unless stated otherwise. “Create and reply” also requires the allowed audience, reference and lifecycle checks. General articles never contain restricted records.

| Store and role | General help | Operational, exceptional and technical tickets | Account, ownership and team tickets | Financial tickets |
| --- | --- | --- | --- | --- |
| Approved · Owner | Read | Store-scoped read, create and reply | Account/ownership requester-only. Team store-scoped for Owners. Read, create and reply. | Owner-only read, create and reply for the approved store. Existing Phase 9 payment history access has its own lifecycle rule. |
| Approved · Manager | Read | Store-scoped read, create and reply, including the seller-visible portion of seeded exceptional complaints | General guidance only | Denied |
| Approved · Staff | Read | Denied | General guidance only | Denied |
| Draft, pending or suspended · Owner | Read | Denied | Read, create and reply only for the Owner’s own account/lifecycle assistance. Team and ownership tickets are unavailable in this mode. | Denied |
| Draft, pending or suspended · Manager/Staff | Read | Denied | General guidance only | Denied |
| Signed out, inactive or foreign membership, or unknown role or lifecycle | No store route or ticket data | Denied | Denied | Denied |

The approved restricted-store exception covers private account/lifecycle assistance. Active Owners can ask about registration, approval, suspension and sign-in or account access. The same Owner retains access to their eligible cases after a store lifecycle change. Loss of the qualifying role or active membership ends access. The fixture validates the intake reason on create, read and reply, and offers no reason reclassification action. Phase 11 denies suspended finance ticket access. Phase 9's existing suspended-store payment history has its own authorization rule. An applicant with no active store cannot use the store route. A separate pre-store help route remains deferred. Staff retain static help for the first fixture slice. A later requester-only staff operational model can be decided separately.

Check visibility, direct route access, query enablement, repository lookup and presentation. Re-authorize every operation before returning data or committing a fixture write, including after an asynchronous delay. Reuse the fixture session generation check used by Analytics to detect same-user re-login. Scope caches by account, store, membership access and normalized read parameters. Cancel stale queries, clear cache and drafts on account transitions, and suppress earlier-store placeholders during loading. A ticket ID resolves only within the caller's authorized store and ticket audience. Financial ticket responses carry only an authorized reference and permissible case content. They provide no path to Phase 9 ledger fields or Phase 10 analytics permission.

## Exceptional complaints and launch obligations

An exceptional fixture case records the authorized order reference, whether a seller raised the issue or it arrived in a seeded consumer-origin example, the complaint reason, an item label and quantity when the affected item is identifiable, a redacted issue summary, dated seller replies and a dated seller-visible MYOON support outcome. The fixture complaint reasons are damaged, defective, incorrect, missing, counterfeit and misrepresented products. Keep the order reference mandatory. A multi-line order requires a unique product and variant label or a valid line number. The stored label comes from the selected order line. A single-line order can supply its own fixture product and variant label. Affected quantity stays optional. Authorized Owners and Managers can open seller-origin cases and see the approved seller-visible fields of seeded consumer-origin cases. Consumer intake itself remains deferred. A seller’s reply adds evidence and context. It cannot independently reject a valid claim or approve a remedy. The support record has no refund, replacement, reverse-logistics, inventory restoration, deduction or penalty action. Routine returns/exchanges remain deferred.

The Indian Consumer Protection (E-Commerce) Rules, 2020 distinguish consumer grievance duties from internal seller-support service targets. Rules 4(4) and 4(5) address the entity’s grievance mechanism, 48-hour acknowledgment and one-month redressal. Rule 6(3) addresses restrictions on a marketplace seller refusing specified remedies in covered circumstances, and Rule 6(4)(b) addresses the seller’s consumer grievance obligations. The 2026 amendment is published with an effective date of **1 January 2027** and includes providing the complainant with a copy of the recorded consumer complaint. Review applicability, disclosure, complaint receipt timestamps and launch readiness with the responsible legal team before production. Do not advertise these deadlines as MYOON seller support targets or infer eligibility from fixture statuses. [2020 Rules](https://consumeraffairs.gov.in/public/upload/files/E%20commerce%20rules_1732703966.pdf) · [Official rules index](https://consumeraffairs.gov.in/pages/consumer-protection-acts) · [2026 amendment](https://consumeraffairs.gov.in/public/upload/files/E%20Commerce%20Amendment%20Rules%202026_1789128659.pdf)

Customer-side intake and tracking would need an authenticated order-bound case, acknowledgment, reference and consumer-visible outcome. Support staff would need a separate authorized case queue, private triage, auditable review and appropriate remedy handoff. The Seller Portal should receive only the approved case subset and seller-reply access. Customer intake and Admin case handling remain future integrations.


## Owner support policy register

| # | Policy | Decision needed | Status |
| --- | --- | --- | --- |
| 1 | Official support email and telephone | Supply and authorize verified seller channels. Confirm the consumer grievance contact independently. | Pending owner decision |
| 2 | Support operating hours | Decide published hours, holidays and timezone. | Pending owner decision |
| 3 | Seller support access | Approve the role, lifecycle and ticket audience matrix, including restricted-store and pre-store assistance. | Pending owner decision |
| 4 | Complaint categories | Approve which families and subcategories appear and what evidence is needed for each. | Pending owner decision |
| 5 | Ticket priority and escalation | Set authorized triage, routing and escalation mechanisms. | Pending owner decision |
| 6 | Response and resolution targets | Set any internal seller-support targets independently of statutory consumer grievance obligations. | Pending owner decision |
| 7 | Reopening and closure | Decide who can reopen/close cases and when a follow-up case is appropriate. | Pending owner decision |
| 8 | Exceptional product-complaint resolution | Approve review roles, evidence process and permitted remedy handoff consistent with law. | Pending owner decision |
| 9 | Financial dispute resolution | Approve restricted case handling and any finance-side action separately. Existing Phase 9 policies stay pending. | Pending owner decision |
| 10 | Evidence attachment requirements | Approve purpose, file restrictions, sensitive-data handling and evidence access. | Pending owner decision |
| 11 | Support data retention | Approve scope, retention and deletion for case records, messages and evidence. | Pending owner decision |
| 12 | Customer grievance and escalation process | Approve intake channels, statutory record handling, responsible teams and customer-visible outcomes. | Pending owner decision |

## Outstanding backend and integration requirements

- Authenticated case creation, list, detail, reply and lookup endpoints. The server derives actor and store membership from authentication, checks current lifecycle, capability and ticket audience every time, rejects unknown access, and enforces scoped reference validation, idempotency and concurrency. Keep role/lifecycle authorization, audit trails and authoritative timestamps on the server.
- Customer-to-admin intake with unique tracking references, receipt and acknowledgment records, redacted seller views, support-controlled status and outcome commits, and distinct internal notes. Actor permissions for any finance, inventory or remedy operations require separate design and approval.
- Private evidence objects with allowed formats, size limits, malware scanning/quarantine, authorization checks, expiring access URLs, retention, secure deletion and audit. Exclude unnecessary personal identifiers, addresses, identity documents, payment details and credentials. Real uploads and even synthetic attachment previews remain approval-gated.
- Approved seller contact configuration and separately approved consumer grievance channels. Any future case notifications need approved recipients, template redaction, delivery safety and case-link authorization. No initial preview calls email, SMS, live chat, WhatsApp, telephony or external AI services.

## Actual pre-edit baseline

The pre-edit checks ran against the existing Seller Portal on 25 November 2026.

| Check | First attempt | Retry |
| --- | --- | --- |
| Shared contracts verification | 111 passed. Contract TypeScript passed. | None required |
| Seller Portal unit suite | 554 passed across 51 files. | None required |
| Analytics unit subset | 42 passed across 6 files. | None required |
| Analytics Playwright subset | 15 passed across the three browser projects. 48.2s. | None required |
| Full Playwright, `npx playwright test --workers=2` | 427 passed, 2 intentional skips, 0 failed. 15.3m. | None required |
| Accessibility within full Playwright | 39 passed, comprising 36 shared axe cases and 3 Analytics axe cases. | None required |
| Seller Portal TypeScript | 0 errors. | None required |
| ESLint | 0 errors, 0 warnings. | None required |
| Production build | Passed. | None required |
| Fixture build | Passed using an explicit fixture mode and isolated temporary output. | None required |
| Production bundle scan | Passed across 73 files and 21 detection rules. | None required |

The two skips are the duplicate Payments and Settlements responsive-matrix invocation in the 360px mobile and 768px tablet projects. Its desktop-project invocation passed and runs all ten explicit viewport sizes. Finance authorization and accessibility coverage ran. Existing assertions were preserved. [Viewport matrix and skip condition](../seller_portal/e2e/payments.spec.ts#L158)

The existing Store Settings 250 ms fixture-latency race remains documented and its test is unchanged. [Store Settings test](../seller_portal/src/features/store/store.test.tsx#L221) · [Phase 10 baseline and earlier retry](MYOON_SELLER_PHASE10_ANALYTICS.md)


## Implementation verification

Intentional test-driven failures used to establish the missing functionality precede the completion runs below. The test counts in this table reflect the executed checks on the implementation.

| Check | First attempt | Retry or final verification |
| --- | --- | --- |
| Shared contract verification | 111 passed, contract typecheck passed. | None required. |
| Seller Portal units | 585 passed, 4 failed in the early development run. The follow-up after navigation and form fixes passed 589 with 1 reply-draft failure. | 592 passed in 54 files after the review corrections. |
| Support-focused units | 23 adapter cases exercised during review, with two expected failures proving the item and stale-access regressions. | 38 passed across adapter, interface and real repository integration tests. |
| Seller Portal TypeScript | A new test passed an unsupported error kind during development. | 0 errors after using the existing unreachable error kind and completing the scope type. |
| ESLint | The initial targeted check flagged test assertions. The first completed whole-portal lint check passed. | Final whole-portal lint passed with 0 warnings and 0 errors. |
| Support Playwright and capture | 39 passed and 9 failed on the initial integrated run. The failures were in search, retry assertions and capture selectors across the three projects. | 48 passed on the selector retry. The final post-review run also passed 48, comprising 45 support checks and 3 opt-in capture checks. |
| Repeated store/account isolation and membership revocation | 18 passed across the three browser projects with three repetitions. | None required. |
| Full Playwright with `npx playwright test --workers=2` | 472 passed, 2 intentional skips, 0 failed in 18.3m. | None required. |
| Accessibility | 15 Support axe analyses passed on the initial integrated run. | 54 analyses passed in the final regression, comprising 36 shared, 3 Analytics and 15 Support scans. |
| Production build | The first build stopped at a temporary fixture reference type mismatch during integration. | Final build passed. |
| Fixture build | The first build stopped at the same type mismatch. | Final explicit fixture build passed in isolated temporary output. |
| Production bundle scan | An early scan during the compile failure checked the baseline bundle only. | Final scan passed on the new release bundle, 78 files and 21 rules. Synthetic Support seeds occur only in the fixture bundle. |

The early portal unit run recorded a focus/validation test, the upcoming Help title and legacy dashboard navigation expectation, and the documented Store Settings revision-mismatch race. The separately scoped dashboard assertion now checks the approved Help destination and still requires Returns to be absent. The Store Settings code, assertion and race documentation were preserved. The review added coverage for preserving a reply across a failed refetch, rejecting invalid line descriptions, and refusing stale role scope before and after a delay.

The two full-regression skips are the mobile and tablet copies of the Payments and Settlements viewport matrix. Its desktop-project invocation passed all ten sizes. Financial authorization and accessibility cases passed. The regular suite excludes the three opt-in screenshot checks from registration. [Existing skip and viewport matrix](../seller_portal/e2e/payments.spec.ts#L158)

Coverage includes help search and no-match, authorized links and FAQ keyboard interaction, empty/loading/error states, category-specific validation, exact store references, escaped text, recoverable create and reply failures, idempotent writes, read-only resolved and closed tickets, restricted-store assistance, private account audiences, finance denials, membership revocation, and delayed store, account and same-user session changes. The tests exercise production repository refusal. Phase 9 financial history and Phase 10 role rules retain their existing gates.

## Visual evidence

The 28 Edge screenshots below contain synthetic fixtures only. Every listed frame is embedded at its original pixel resolution in the [visual verification PDF](screenshots/help-support/MYOON-Help-Support-Verification.pdf). The browser checks cover the ten requested viewport sizes and mobile bottom-navigation clearance. Screenshots cover desktop, tablet and mobile, plus keyboard/error and permission states.

| PDF page | Screenshot | PNG file | Viewport |
| --- | --- | --- | --- |
| 1 | Help Center and ticket workspace | [desktop-1440-help-center-and-tickets.png](screenshots/help-support/desktop-1440-help-center-and-tickets.png) | 1440 × 900 |
| 2 | Help search and expanded FAQ | [desktop-1440-help-search-expanded-faq.png](screenshots/help-support/desktop-1440-help-search-expanded-faq.png) | 1440 × 900 |
| 3 | Help search with no matching topics | [desktop-1440-help-search-no-match.png](screenshots/help-support/desktop-1440-help-search-no-match.png) | 1440 × 900 |
| 4 | Create an order support request | [desktop-1440-create-order-request.png](screenshots/help-support/desktop-1440-create-order-request.png) | 1440 × 900 |
| 5 | Keyboard-focused mobile form errors | [mobile-360-accessible-form-errors.png](screenshots/help-support/mobile-360-accessible-form-errors.png) | 360 × 800 |
| 6 | Created ticket and seller reply | [desktop-1440-created-ticket-with-reply.png](screenshots/help-support/desktop-1440-created-ticket-with-reply.png) | 1440 × 900 |
| 7 | Exceptional complaint intake | [tablet-768-exceptional-complaint-intake.png](screenshots/help-support/tablet-768-exceptional-complaint-intake.png) | 768 × 1024 |
| 8 | Seeded consumer-origin complaint | [tablet-768-consumer-origin-complaint.png](screenshots/help-support/tablet-768-consumer-origin-complaint.png) | 768 × 1024 |
| 9 | Resolved exceptional complaint | [tablet-768-exceptional-complaint-outcome.png](screenshots/help-support/tablet-768-exceptional-complaint-outcome.png) | 768 × 1024 |
| 10 | Pending-store Owner assistance | [tablet-768-pending-store-help.png](screenshots/help-support/tablet-768-pending-store-help.png) | 768 × 1024 |
| 11 | Pending-store request form | [tablet-768-pending-store-account-request.png](screenshots/help-support/tablet-768-pending-store-account-request.png) | 768 × 1024 |
| 12 | Suspended-store private conversation | [desktop-1440-suspended-store-conversation.png](screenshots/help-support/desktop-1440-suspended-store-conversation.png) | 1440 × 900 |
| 13 | Authorized Owner financial ticket | [desktop-1440-owner-financial-ticket.png](screenshots/help-support/desktop-1440-owner-financial-ticket.png) | 1440 × 900 |
| 14 | Manager financial ticket denial | [desktop-1440-manager-financial-ticket-denial.png](screenshots/help-support/desktop-1440-manager-financial-ticket-denial.png) | 1440 × 900 |
| 15 | Staff general help | [mobile-360-staff-general-help.png](screenshots/help-support/mobile-360-staff-general-help.png) | 360 × 800 |
| 16 | Mobile complaint details | [mobile-360-complaint-detail.png](screenshots/help-support/mobile-360-complaint-detail.png) | 360 × 800 |
| 17 | Mobile reply and navigation clearance | [mobile-360-conversation-reply-clearance.png](screenshots/help-support/mobile-360-conversation-reply-clearance.png) | 360 × 800 |
| 18 | Mobile More navigation | [mobile-360-more-menu.png](screenshots/help-support/mobile-360-more-menu.png) | 360 × 800 |
| 19 | Help Center at 1920 x 1080 | [viewport-1920x1080-help-center.png](screenshots/help-support/viewport-1920x1080-help-center.png) | 1920 × 1080 |
| 20 | Help Center at 1440 x 900 | [viewport-1440x900-help-center.png](screenshots/help-support/viewport-1440x900-help-center.png) | 1440 × 900 |
| 21 | Help Center at 1366 x 768 | [viewport-1366x768-help-center.png](screenshots/help-support/viewport-1366x768-help-center.png) | 1366 × 768 |
| 22 | Help Center at 1280 x 800 | [viewport-1280x800-help-center.png](screenshots/help-support/viewport-1280x800-help-center.png) | 1280 × 800 |
| 23 | Help Center at 1200 x 800 | [viewport-1200x800-help-center.png](screenshots/help-support/viewport-1200x800-help-center.png) | 1200 × 800 |
| 24 | Help Center at 1100 x 800 | [viewport-1100x800-help-center.png](screenshots/help-support/viewport-1100x800-help-center.png) | 1100 × 800 |
| 25 | Help Center at 1024 x 768 | [viewport-1024x768-help-center.png](screenshots/help-support/viewport-1024x768-help-center.png) | 1024 × 768 |
| 26 | Help Center at 768 x 1024 | [viewport-768x1024-help-center.png](screenshots/help-support/viewport-768x1024-help-center.png) | 768 × 1024 |
| 27 | Help Center at 390 x 844 | [viewport-390x844-help-center.png](screenshots/help-support/viewport-390x844-help-center.png) | 390 × 844 |
| 28 | Help Center at 360 x 800 | [viewport-360x800-help-center.png](screenshots/help-support/viewport-360x800-help-center.png) | 360 × 800 |

## Exact changed files

The visual evidence table lists the added PNGs by filename in each link. The other changed files are listed below.

- `seller_portal/src/app/layout/AppShell.tsx`
- `seller_portal/src/app/layout/FixtureBanner.tsx`
- `seller_portal/src/app/layout/nav-items.ts`
- `seller_portal/src/app/lazy-routes.tsx`
- `seller_portal/src/app/not-configured-repositories.ts`
- `seller_portal/src/app/repositories.ts`
- `seller_portal/src/app/routes.tsx`
- `seller_portal/src/features/dashboard/presentation/dashboard.test.tsx`
- `seller_portal/src/fixtures/index.ts`
- `seller_portal/src/fixtures/payments.ts`
- `seller_portal/src/features/support/SupportRoute.tsx`
- `seller_portal/src/features/support/adapters/fixture-support-repository.test.ts`
- `seller_portal/src/features/support/adapters/fixture-support-repository.ts`
- `seller_portal/src/features/support/adapters/support-seed.ts`
- `seller_portal/src/features/support/domain/support-access.ts`
- `seller_portal/src/features/support/domain/support-types.ts`
- `seller_portal/src/features/support/domain/support-validation.ts`
- `seller_portal/src/features/support/presentation/HelpCenter.tsx`
- `seller_portal/src/features/support/presentation/NewSupportTicketPage.tsx`
- `seller_portal/src/features/support/presentation/SupportFeedback.tsx`
- `seller_portal/src/features/support/presentation/SupportPage.tsx`
- `seller_portal/src/features/support/presentation/SupportTicketPage.tsx`
- `seller_portal/src/features/support/presentation/help-content.ts`
- `seller_portal/src/features/support/presentation/support-pages.test.tsx`
- `seller_portal/src/features/support/presentation/support.css`
- `seller_portal/src/features/support/support-integration.test.tsx`
- `seller_portal/src/features/support/support-queries.ts`
- `seller_portal/e2e/screenshots-support.spec.ts`
- `seller_portal/e2e/support.spec.ts`
- `docs/MYOON_SELLER_PHASE11_HELP_SUPPORT.md`
- `docs/screenshots/help-support/MYOON-Help-Support-Verification.pdf`

## Recovery and visual approval

The preapproval archive contains **356 workspace files** and an internal SHA-256 manifest. The archive was verified against all baseline source files at the pre-edit checkpoint and its SHA-256 matches after implementation. Private environment files, installed dependencies and generated builds are excluded. Archive SHA-256 `c0c51d907ca2dfc5be1152fc2154e8a72b3a9d9c84a60e67130d6332b36ce518`. [Verified recovery ZIP](recovery/2026-11-25-help-support-phase11-preapproval.zip)

The full regression regenerates some older PNGs. The previous galleries were restored and verified against all 304 pre-run files. Phase 8 stays deferred, all 13 Phase 9 financial policy decisions remain pending, and the 12 support policy decisions above await owner decisions.

Phase 11 awaits visual approval. Final frontend integration and stabilization start after that checkpoint.
