# Project overview
WearNow is a location-aware, multi-boutique fashion marketplace with an initial Chennai launch target. The current repository is a Flutter customer frontend, package `wearnow_customer`, with configurable display name currently defaulting to Customer App.

## Current
- Shopping discovery, product/store details, wishlist, separate boutique carts, checkout preview, sample order screens and Account landing exist.
- Authentication screens are migrated Flutter UI; their repository intentionally provides no live authentication.
- [Feature status](FEATURE_STATUS.md) records source and verification evidence. A frontend milestone is not a launched service.
- Local sample data is not a verified boutique offer, account record, stock count or completed purchase.

## Approved product requirements
One boutique per checkout; separate saved carts; correct variants; exact Money; original historical snapshots; planned delivery/pickup, eligible online/COD and WearNow-managed riders. See [business rules](BUSINESS_RULES.md).

## Future and unverified
No backend provider is selected by this documentation task. Node/PostgreSQL/PostGIS/Prisma/Supabase/Firebase were explored historically; none is a current customer-app dependency. Production readiness, publishing rights for all inherited assets and owner approval of every recent screenshot are unverified. Stylist AI remains last.
