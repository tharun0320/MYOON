# MYOON Seller Portal · Phase 6 Store Settings

## Existing functionality audit

The seller shell already links to `/s/:storeId/store` and the onboarding status page links to `/s/:storeId/store/hours`. The existing settings combined storefront identity, a free-text address, contacts, preset image URLs, verification flags, delivery policy and tax details. A second screen edited the weekly schedule and date exceptions. Both read `SellerStoreDetails` through the seller store repository. Store membership resolves before entering the shell. The details query uses account and store identifiers, and sign-out clears the query cache.

| Area | Existing support | Phase 6 presentation |
| --- | --- | --- |
| Store profile | Direct revision-checked name and description edits, read-only category/fashion groups | Store profile with customer-facing labels and separate branding controls |
| Branding | Existing logo and cover URLs, clearing both values, file rules on onboarding Screen 3 | Square logo, wide storefront preview, independent local file choices and saved-image removals |
| Location | One address line in the store contract, optional email and phone, address changes clear location verification | Separate location and contact section. Registered state is locked. The onboarding-only structured address cannot be read from the store settings repository |
| Weekly hours | Seven days, 24-hour values, split intervals, overnight times, overlap validation, store timezone and revision | Weekly editor with Monday copy to open days, per-day errors, explicit discard and conflict handling |
| Exceptions | One closure or special-hours interval per date, optional reason, duplicate confirmation, edit and remove | Date exceptions under Store availability, including saved past entries and a confirmation dialog before removal |
| Store status | Draft, pending, approved and suspended store values. Seller application approval and rejection are separate statuses on a separate contract | Store approval, time-based schedule status and delivery policy shown separately |
| Business and tax | Read-only legal name, GST registration, GSTIN, taxpayer type, registration state and verification status | Read-only values for owners and managers, masked GSTIN, sample verification clearly labelled |

Store name and description currently use the proposed direct profile write. No store-profile change-request contract, pending request record or reviewer message exists in the settings repository. The product review queue is product-specific. Store approval, suspension, location verification, delivery policy and tax records remain outside seller writes. The store details contract has no independent live activation field. An approved store can still be outside its schedule or have a non-active delivery policy.

## Design and implementation

Keep the portal shell, shared inputs and buttons, self-hosted Inter, and the approved palette. Use a single white surface with a local section navigation, clear dividers and compact status dots. Use the onboarding image-preview rules and address/hours visual language without editing onboarding. On phones the navigation wraps and interval controls stack.

1. Capture the source archive, before screenshots, and baseline test results.
2. Keep the two legacy entry points and introduce one account/store-scoped settings layout. Place identity and branding, location and contact, hours, availability, and tax in their own sections.
3. Preserve repository checks and scope the form draft to the current account, store and settings section. Use revision tokens and explicit reapplication of edited values after conflict.
4. Verify normal, read-only, failure and concurrent states against the fixture repository. Exercise the existing regression suites and review the rendered pages in Edge.

### Review of the rendered interface

The Edge review used onboarding Screen 2 for protected field labels, Screen 3 for independent image previews, and Screen 4 for the schedule and compact location note. Overview, Products and Inventory guided the left edge alignment, section navigation, status dots and action proportions. The review led to a three-column weekly schedule at desktop sizes, a single settings navigation row at tablet widths and two rows at phone widths. The gallery includes the address warning, enabled save controls, modal focus states and a split shift that closes after midnight. [Screenshot gallery](screenshots/store-settings/README.md)

## References used

- Installed Anthropic Frontend Design skill for form hierarchy, labels and visual self-review. Public UI/UX Pro Max guidance for touch targets and contrast. [Anthropic Frontend Design](https://github.com/anthropics/skills/tree/main/skills/frontend-design) · [UI/UX Pro Max](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill)
- Impeccable and Hallmark for critique against the existing visual system. Taste Skills for checking the rendered page. Antigravity Awesome Skills as a public design-reference catalogue. [Impeccable](https://github.com/pbakaus/impeccable) · [Hallmark](https://github.com/Nutlope/hallmark) · [Taste Skills](https://github.com/Leonxlnx/taste-skill) · [Antigravity Awesome Skills](https://github.com/sickn33/antigravity-awesome-skills)
- Vercel Web Interface Guidelines and W3C target-size guidance for mobile controls, labels, focus and status feedback. Browser checks use the installed Edge and the project's existing Playwright and axe. [Vercel Web Interface Guidelines](https://vercel.com/design/guidelines) · [W3C target size](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) · [Playwright accessibility testing](https://playwright.dev/docs/accessibility-testing)
- Shopify documents public store profile details separately from registered business details. Stripe separates public contact information from business verification and live activation. [Shopify store details](https://help.shopify.com/en/manual/online-sales-channels/shop/manage-shop-store/customize) · [Shopify business details](https://changelog.shopify.com/posts/business-details-section-in-admin-general-settings) · [Stripe account setup](https://docs.stripe.com/get-started/account/set-up)
- Google Business Profile documents regular hours, split shifts and special hours separately from temporary closure. Amazon Seller Central documents vacation listing status under Account Info. MYOON uses its existing single-date exception model. [Google Business Profile hours](https://support.google.com/business/answer/15300403) · [Google closure states](https://support.google.com/business/answer/15300196) · [Amazon Seller Central](https://sellercentral.amazon.com/seller-forums/discussions/t/bdc20090d2d9189855ec4624b780fc79)
- Flipkart's public seller documentation describes the seller profile and GST-based onboarding. Meesho's learning hub distinguishes the customer-facing store name from GST details and describes support-managed account corrections. The authenticated settings interfaces were unavailable to public review. [Flipkart Seller Hub](https://seller.flipkart.com/) · [Flipkart profile documentation](https://seller.flipkart.com/api-docs/FMSAPI.html) · [Meesho seller registration](https://supplier.int.meeshogcp.in/learning-hub/lessons/how-to-register-on-meesho-lesson) · [Meesho account changes](https://supplier.int.meeshogcp.in/learning-hub/lessons/how-to-update-your-credentials-and-gstin)

## Backend and contract verification still required

- Connect and verify server-side membership, role, store-status checks and compare-and-set updates for the proposed store operations. The production repository still fails closed.
- Define a store-level moderation and reviewer-message contract if MYOON requires review of profile edits before publishing. Define a separate activation or pause model before exposing such controls.
- Expose a store-scoped structured address with enforced GST-state consistency if the portal needs separate PIN, locality and address fields. The legacy text address cannot enforce an address-to-state match. Location review remains under MYOON control.
- Provide authenticated media storage, server-side file checks and approval before supporting real uploads. Validate tax field access and return masked identifiers server-side. The settings contracts do not supply business ownership type, PAN or bank details.

## Recovery

The [pre-change archive](recovery/2026-11-24-store-settings-phase6/before-source.tar.gz) contains the seller portal source, tests and configuration, shared contract source, dependency manifests and the previous store design notes. It includes 349 archive entries. SHA-256 is `4E3B4B6C64CCABEBC00F3FA77FE7E1AE372B7680DA671D982567553A164FD360`.

Pre-change checks passed 111 contract tests, 477 Seller Portal unit tests, 381 Playwright tests, and [15 repeated inventory store-switching tests](recovery/2026-11-24-store-settings-phase6/baseline-inventory-stability.log).

## Changed source and test files

| Area | Exact files |
| --- | --- |
| Route entry | [routes.tsx](../seller_portal/src/app/routes.tsx), [lazy-routes.tsx](../seller_portal/src/app/lazy-routes.tsx) |
| Settings layout and navigation | [StoreSettingsPage.tsx](../seller_portal/src/features/store/presentation/StoreSettingsPage.tsx), [StoreNavTabs.tsx](../seller_portal/src/features/store/presentation/StoreNavTabs.tsx), [StoreStatusBanner.tsx](../seller_portal/src/features/store/presentation/StoreStatusBanner.tsx), [StoreSettingsUi.tsx](../seller_portal/src/features/store/presentation/StoreSettingsUi.tsx), [store-settings-labels.ts](../seller_portal/src/features/store/store-settings-labels.ts), [store.css](../seller_portal/src/shared/styles/store.css) |
| Profile, media, delivery and tax | [StoreProfilePage.tsx](../seller_portal/src/features/store/presentation/StoreProfilePage.tsx), [StoreBrandingImage.tsx](../seller_portal/src/features/store/presentation/StoreBrandingImage.tsx), [StoreConfigOverview.tsx](../seller_portal/src/features/store/presentation/StoreConfigOverview.tsx) |
| Hours and availability | [StoreHoursPage.tsx](../seller_portal/src/features/store/presentation/StoreHoursPage.tsx), [StoreAvailability.tsx](../seller_portal/src/features/store/presentation/StoreAvailability.tsx), [StoreClosuresSection.tsx](../seller_portal/src/features/store/presentation/StoreClosuresSection.tsx), [ClosureModal.tsx](../seller_portal/src/features/store/presentation/ClosureModal.tsx) |
| Data refresh and mutation results | [store-queries.ts](../seller_portal/src/features/store/store-queries.ts) |
| Unit verification | [store.test.tsx](../seller_portal/src/features/store/store.test.tsx), [store-settings.test.tsx](../seller_portal/src/features/store/store-settings.test.tsx) |
| Browser verification | [store.spec.ts](../seller_portal/e2e/store.spec.ts), [store-settings-phase6.spec.ts](../seller_portal/e2e/store-settings-phase6.spec.ts), [a11y.spec.ts](../seller_portal/e2e/a11y.spec.ts), [screenshots-store.spec.ts](../seller_portal/e2e/screenshots-store.spec.ts) |

The source and test list was verified by SHA-256 comparison with the recovery archive. Phase 6 documentation and evidence are this design note, the indexed [screenshot gallery](screenshots/store-settings/README.md), and the recovery archive and verification logs linked in this document.

## Verification results

| Check | Result |
| --- | --- |
| TypeScript and ESLint | Seller Portal and contracts TypeScript passed. Seller Portal ESLint passed with zero warnings. [Portal checks](recovery/2026-11-24-store-settings-phase6/phase6-static-build.log) |
| Contract and portal unit suites | 111/111 contract tests and 486/486 portal tests. [Unit output](recovery/2026-11-24-store-settings-phase6/phase6-unit.log) |
| Store Settings Playwright | 45/45 focused functional and visual checks. [Focused output](recovery/2026-11-24-store-settings-phase6/phase6-focused-playwright.log) |
| Full Playwright regression | 396/396, including 33 axe checks and all three Store Settings axe projects. [Regression output](recovery/2026-11-24-store-settings-phase6/phase6-full-playwright.log) |
| Repeated store switching | 15/15 Store Settings and 15/15 Inventory checks across the three Edge projects. [Stability output](recovery/2026-11-24-store-settings-phase6/phase6-switching-stability.log) |
| Responsive and visual review | All five sections checked at 10 viewport sizes. 48 linked PNGs validated against the gallery, including the requested viewport dimensions. [Screenshot gallery](screenshots/store-settings/README.md) |
| Production and fixture builds | Both builds passed. The production bundle scan checked 65 files against 21 rules. [Production build and scan](recovery/2026-11-24-store-settings-phase6/phase6-static-build.log) · [Fixture build](recovery/2026-11-24-store-settings-phase6/phase6-fixture-build.log) |
| Production browser smoke | All five Store Settings routes required authentication. Fixture sign-ins were absent. [Edge smoke output](recovery/2026-11-24-store-settings-phase6/phase6-production-smoke.log) |

The permission checks exercise owners, managers, staff, pending and suspended stores. Delayed responses are covered across stores and across accounts sharing a store. Tests also cover failed reads and writes, save-then-refresh failures, revision conflicts, overnight overlap, replacement of date exceptions, and mobile save action clearance.

Two existing registration tests failed during the concurrent unit and browser run. The registration test file matched the recovery archive and the complete unit suite passed when rerun on its own.

The first switching repeat shared the full regression's preview server and lost the server when that run finished. The dedicated fixture preview completed all 30 repetitions.

## Availability final polish · 24 November 2026

The availability summary now shows three fields in the existing layout. Scheduled business hours describe the result of the existing schedule evaluation and show the relevant saved hours or date exception. MYOON store approval displays the saved store status with the existing status dot. Customer availability explains what can be confirmed from that status.

| Store state | Customer availability |
| --- | --- |
| Suspended | **Unavailable to customers** during and outside scheduled hours. The supporting text explains that scheduled hours do not override MYOON's suspension. |
| Pending or draft | **Availability unconfirmed**. Scheduled business hours do not establish customer availability before MYOON approval. |
| Approved | **Availability unconfirmed**. The store data establishes approval and the saved schedule. Independent activation and customer order acceptance still need an authoritative source. |

This refinement uses the existing schedule evaluator, date exceptions, store status, membership restrictions, and design tokens. The weekly hours editor, the other Store Settings sections, and the underlying write paths retain their approved behavior. [Before-and-after gallery at five viewport sizes](screenshots/store-settings-final-polish/README.md)

### Pre-change baseline

| Check | Observed result |
| --- | --- |
| Contract and portal unit tests | 111/111 contracts and 486/486 portal tests. [Unit baseline](recovery/2026-11-24-store-settings-final-polish/baseline-unit.log) |
| Full Playwright regression | 395/396. The existing mobile Products screenshot test exceeded its 30-second limit during the concurrent browser runs and passed on an isolated recheck. [Regression baseline](recovery/2026-11-24-store-settings-final-polish/baseline-playwright.log) · [Isolated rechecks](recovery/2026-11-24-store-settings-final-polish/baseline-browser-rechecks.log) |
| Store Settings browser checks | 45/45 within the full baseline run. [Regression baseline](recovery/2026-11-24-store-settings-final-polish/baseline-playwright.log) |
| Repeated store switching | 28/30 during the concurrent browser runs. Both failures were in the existing desktop Inventory test waiting for the new store URL. A five-run isolated recheck passed 5/5. [Switching baseline](recovery/2026-11-24-store-settings-final-polish/baseline-switching.log) · [Isolated rechecks](recovery/2026-11-24-store-settings-final-polish/baseline-browser-rechecks.log) |

The earlier Phase 6 concurrent-run registration timing failures remain documented above. Registration passed in this polish baseline without test changes.

### Changed files and recovery

- [StoreAvailability.tsx](../seller_portal/src/features/store/presentation/StoreAvailability.tsx) is the only application source change.
- [store-availability.test.tsx](../seller_portal/src/features/store/store-availability.test.tsx) adds 12 focused state checks.
- [store-settings-phase6.spec.ts](../seller_portal/e2e/store-settings-phase6.spec.ts) checks suspension during and outside scheduled hours in each Edge project.
- [a11y.spec.ts](../seller_portal/e2e/a11y.spec.ts) scans the suspended and pending availability views using the existing axe configuration.
- This design note, the [30-image gallery and index](screenshots/store-settings-final-polish/README.md), and the linked recovery and validation records document this refinement.

The [pre-change source archive](recovery/2026-11-24-store-settings-final-polish/before-source.tar.gz) contains 355 entries. Its SHA-256 is `2CB297C8563D066410171CEF31040529B12D406F98F8AD93BA8FC1203F3B3C2F`. The archive was extracted for comparison with the final source.

### Post-change verification

| Check | Result |
| --- | --- |
| TypeScript, ESLint and builds | Both TypeScript checks, zero-warning ESLint, production build, fixture build and the production bundle scan passed. [Static and build output](recovery/2026-11-24-store-settings-final-polish/final-static.log) |
| Contract and portal unit suites | 111/111 contract tests and 498/498 portal unit tests. The 12 new tests cover approval states, schedule availability, holidays, split and overnight ranges, and staff permissions. [Unit output](recovery/2026-11-24-store-settings-final-polish/final-unit.log) |
| Playwright | 399/399 overall and 48/48 Store Settings checks within that run. The new suspension scenario passed in all three Edge projects. [Full regression output](recovery/2026-11-24-store-settings-final-polish/final-playwright.log) |
| Axe | 33/33 accessibility checks within the full regression. The Store Settings checks included approved, suspended and pending availability in all three Edge projects. [Full regression output](recovery/2026-11-24-store-settings-final-polish/final-playwright.log) |
| Repeated store switching | 15/15 Store Settings and 15/15 Inventory checks in the dedicated Edge run. [Switching output](recovery/2026-11-24-store-settings-final-polish/final-switching.log) |
| Visual verification | 15 before and 15 after Edge captures cover the three store states at all five requested viewport sizes. The summary passed horizontal overflow, label clipping and mobile navigation clearance checks at every size. [Gallery](screenshots/store-settings-final-polish/README.md) · [Before checks](recovery/2026-11-24-store-settings-final-polish/baseline-visual.log) · [After checks](recovery/2026-11-24-store-settings-final-polish/final-visual.log) |

The new suspended-store regression test failed against the original summary as expected. [Pre-change test output](recovery/2026-11-24-store-settings-final-polish/availability-red.log)
