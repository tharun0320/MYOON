#requires -Version 7.0
# Preparation only. Generates request contracts; performs NO network operations.
# Gate C is blocked until identity, isolation, fixtures and writes are approved.
[CmdletBinding()]
param()
$address='c0100000-0000-4000-8000-000000000008'
$request='c0100000-0000-4000-8000-000000000011'
$body=@{p_store_id='gate-c-010-store';p_address_id=$address;p_request_id=$request}
@(
  @{Name='Hidden draft';Method='POST';Path='/rest/v1/rpc/checkout_quote';Body=$body;ExpectedStatus='DELIVERY_UNAVAILABLE';ExpectedReason='STORE_UNAVAILABLE';NoPayablePricing=$true},
  @{Name='READY arithmetic';Method='POST';Path='/rest/v1/rpc/checkout_quote';Body=$body;BlockedBy='Separate isolated target and explicit fixture activation approval';ExpectedStatus='READY';ExpectedPricing=@{subtotal_paise=150000;delivery_fee_paise=10000;tax_included_in_subtotal_paise=7143;cgst_paise=3572;sgst_paise=3571;igst_paise=0;delivery_tax_paise=1525;delivery_cgst_paise=763;delivery_sgst_paise=762;total_tax_informational_paise=8668;total_payable_paise=160000}},
  @{Name='Replay identical request';Method='POST';Path='/rest/v1/rpc/checkout_quote';Body=$body;Expected='Same quote_id, pricing and expiry; exactly one retained quote for this owner/request'},
  @{Name='Anonymous denial';Method='POST';Path='/rest/v1/rpc/checkout_quote';Body=$body;ExpectedHttp=@(401,403)},
  @{Name='Foreign address';Method='POST';Path='/rest/v1/rpc/checkout_quote';Body=$body;Actor='Separately authorized second test identity';ExpectedStatus='ADDRESS_REQUIRED';NoPayablePricing=$true},
  @{Name='Foreign quote';Method='POST';Path='/rest/v1/rpc/checkout_quote_status';Body=@{p_quote_id='<captured owned fixture quote UUID>'};Actor='Separately authorized second test identity';ExpectedStatus='QUOTE_UNAVAILABLE';NoPayablePricing=$true},
  @{Name='Coverage denial';Mutation='Only fixture address postal_code -> 600019 via address_save';FreshRequest=$true;ExpectedStatus='DELIVERY_UNAVAILABLE';ExpectedReason='COVERAGE_UNAVAILABLE';NoPayablePricing=$true},
  @{Name='Missing fee';Mutation='Only fixture policy base_fee_paise -> NULL';FreshRequest=$true;ExpectedStatus='DELIVERY_POLICY_UNAVAILABLE';ExpectedReason='DELIVERY_FEE_UNCONFIGURED';NoPayablePricing=$true},
  @{Name='Explicit zero fee';Mutation='Only fixture policy base_fee_paise -> 0';FreshRequest=$true;ExpectedStatus='READY';ExpectedTotalPaise=150000},
  @{Name='Minimum';Mutation='Only fixture policy min_order_paise -> 150001';FreshRequest=$true;ExpectedStatus='MINIMUM_ORDER_NOT_MET';ExpectedShortfallPaise=1;NoPayablePricing=$true},
  @{Name='Threshold';Mutation='Only fixture policy free_delivery_threshold_paise -> 150000';FreshRequest=$true;ExpectedStatus='READY';ExpectedTotalPaise=150000},
  @{Name='Missing tax';Mutation='Only fixture tax profile verification_status -> unverified';FreshRequest=$true;ExpectedStatus='TAX_CONFIGURATION_INCOMPLETE';NoPayablePricing=$true},
  @{Name='Price change';Mutation='Only fixture offer price_paise -> 150001';Call='checkout_quote_status(captured quote UUID)';ExpectedStatus='PRICE_CHANGED';NoPayablePricing=$true},
  @{Name='Availability change';Mutation='Only fixture offer in_stock -> false';Call='checkout_quote_status(captured quote UUID)';ExpectedStatus='STOCK_CHANGED';NoPayablePricing=$true},
  @{Name='Cart change';Mutation='Only fixture cart line quantity -> 2 via cart_mutate';Call='checkout_quote_status(captured quote UUID)';ExpectedStatus='QUOTE_INVALIDATED';NoPayablePricing=$true},
  @{Name='Policy change';Mutation='Only fixture policy base_fee_paise -> 10001';Call='checkout_quote_status(captured quote UUID)';ExpectedStatus='QUOTE_INVALIDATED';NoPayablePricing=$true},
  @{Name='Expired quote';Action='Wait beyond captured server expiry (60s fixture TTL)';Call='checkout_quote_status(captured quote UUID)';ExpectedStatus='QUOTE_EXPIRED';NoPayablePricing=$true},
  @{Name='Replay changed inputs';Mutation='Change fixture quantity via cart_mutate';Call='checkout_quote with original request UUID';ExpectedStatus='REQUEST_CONFLICT';NoPayablePricing=$true}
) | ConvertTo-Json -Depth 8
