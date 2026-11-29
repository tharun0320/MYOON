# Business rules
These are approved requirements; the last column describes current frontend compatibility, not a live service.

| Requirement | Current source/limit |
|---|---|
| Multiple boutiques | Shared catalog supplies typed store IDs; sample records only |
| Separate saved carts | CartState retains selections grouped into StoreCart; memory/session only |
| Exactly one boutique per checkout | CartCheckoutIntent and checkout store ID bind to one saved cart; never merge subtotals |
| Delivery and pickup | Typed FulfillmentMethod and preview capabilities; no verified service coverage |
| WearNow riders | Planned; no rider assignment or live GPS |
| Online payment and eligible COD | Typed CheckoutPaymentMethod; preview controls only; no payment SDK/service |
| Chennai launch | Intended target; some isolated WN_UI order fixtures retain original USD/US provenance |
| Size/color accuracy | Product variants and CartOptions validated by CartPreviewPolicy; do not invent missing selectors |
| Variant inventory | Typed availability/limits exist; debug fixtures are not real stock or reservations |
| Exact money | Money stores integer unitMinor/currency; Cart and Checkout use integer arithmetic |
| No fabricated commercial facts | Unknown charges remain unknown, not zero; no invented discounts, ETA or payment success |
| Historical records | OrderListEntry items retain historical unit/line snapshots; never resolve current prices for history |
| Truthful service status | Preview auth, checkout, order confirmation and timeline cannot claim operational services |

## Money and discrepancies
[Money](../../lib/core/commerce/commerce_models.dart) validates safe nonnegative integers with a 2-decimal convention. [Cart totals](../../lib/features/cart/domain/cart_order_totals.dart) reject wrong-store, currency/subtotal mismatch and missing required charges. Explicit zero is different from unknown.

Legacy [ProductModel](../../lib/features/home/data/models/product_model.dart) still exposes double price/originalPrice. [ProductCardData](../../lib/core/models/product_card_data.dart) parses their decimal string representation into minor units without multiplying/rounding a double. This is a compatibility boundary, not the desired future API contract; do not extend decimal fields or silently refactor them during another task.

Checkout pricing and Cart totals currently have separate typed quote contracts. Future integration needs an approved mapping and quote validity/expiry policy; none is wired to a quote service. Order Confirmation is a named debug scenario, not the result of an order submission. My Orders is empty by default; only explicit debug sample opt-in yields source mock orders. No durable cart/wishlist persistence or account synchronization exists.
