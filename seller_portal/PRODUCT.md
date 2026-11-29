# Product

<!-- impeccable:product-schema 1 -->

<!-- Written for Phase 12 (2026-11-26) from the owner's Phase 12 brief and the seller_portal codebase.
     The brief answered init's interview questions, so no separate interview was run; every fact
     below is either from that brief or read from the code, and open decisions are marked. -->

## Platform

web

## Users

- **Store owners**: run one or more participating fashion stores on MYOON. They decide prices, approve cancellations, manage the team and are the only role that sees payments and settlements.
- **Store managers**: run day-to-day operations for a store; can see analytics and decide cancellation requests.
- **Store operational staff** (labelled "Staff"; e.g. counter staff): advance orders, pack and hand over to riders, keep stock right. They see only what their role allows.

Typical situation: at a counter or back-office desk during store hours, often interrupted, sometimes on a phone. The job is to keep orders moving, keep the catalog and stock correct, and know whether the store is healthy.

## Product Purpose

MYOON is a fashion marketplace connecting customers with participating fashion stores and sellers. The Seller Portal helps those sellers manage products, inventory, orders, store operations, payments, analytics and support efficiently. Success means a seller can see what needs action, act on it correctly, and trust every number on the screen.

## Positioning

A marketplace admin built specifically for physical fashion stores selling through MYOON: store-scoped workspaces (switch between stores you belong to), role-limited views, and order flows that end in a rider handover from the store.

## Operating Context

- Store-scoped routes (`/s/:storeId/...`); a person may belong to several stores and switch between them.
- Roles: Owner, Manager, Staff. Navigation entries and actions are hidden or refused by capability.
- Phones: five-tab bottom bar (Overview, Orders, Products, Inventory, More). Tablet: icon rail. Desktop: sidebar.
- The backend is intentionally not connected yet; fixture builds (`--mode fixtures`) show synthetic stores, people and orders and say so.

## Capabilities and Constraints

- Implemented and approved: seven-screen seller onboarding, Store Overview, Orders and Order Details, Products, Inventory and Pricing, Store Settings, Team, Payments and Settlements (Owner-only), Analytics (Owners and Managers), Help & Support.
- Returns and Refunds is deferred by the client's launch requirements. Do not design or imply it.
- Business rules are fixed: order lifecycle, product moderation, inventory rules, revision checks, idempotency, store/account isolation, production fail-closed behaviour.
- Values the backend cannot provide are shown as unavailable, never invented.
- Stack: React 19, TypeScript, Vite, TanStack Query, plain CSS with custom properties. No component library.

## Brand Commitments

- Name and logo: MYOON (wordmark + mark), "MYOON | Seller" in the shell.
- Fixed brand palette: Blueberry Purple #433B88, Turquoise Blue #00A8A8, Accessible Dark Teal #006B6B, Chocolate Brown #462A20, Icy Glaze #E9EDF8, Pearl White #F8F8FC, Slate Gray #788397, Silver #DDE3EF, Soft Lavender #B7B9E6. Semantic assignments may change; the palette may not without approval.
- Typeface: Inter (self-hosted) is an intentional owner choice. Detector warnings about Inter being common are a known, accepted trade-off.
- Personality: professional, contemporary, confident, trustworthy, operationally efficient, refined, fashion-aware, commercially credible.
- Must not resemble: a generic AI SaaS dashboard, a template marketplace, a startup landing page, a decorative banking app, a Dribbble concept, or a Tailwind/shadcn starter.

## Evidence on Hand

- Synthetic fixture stores, orders, products and product thumbnails (`src/fixtures/`, `src/fixtures/demo-thumbs/`). They are labelled as fixtures and must never be presented as real sellers or results.
- No real customer data, testimonials or performance claims exist. Do not fabricate statistics.

## Product Principles

1. The next action is always obvious: what needs the seller now comes before what is merely interesting.
2. Every number is honest: real, labelled, or explicitly unavailable.
3. Role and store boundaries are part of the design, not an afterthought: never show what the person cannot use.
4. Dense where the work is dense (tables, queues), calm everywhere else.
5. Fashion shows through product imagery and precise detail, not through decoration on operational screens.

## Accessibility & Inclusion

- WCAG 2.2 AA is the working target; automated axe scans are part of the regression suite but do not by themselves prove compliance.
- 44px minimum touch targets on touch layouts, visible focus, reduced-motion support, no horizontal page scroll down to 360px.
- Indian English, rupee amounts with Indian digit grouping.
