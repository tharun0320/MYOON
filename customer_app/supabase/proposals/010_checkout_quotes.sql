-- ============================================================================
-- MYOON Checkout Stage 2: Authoritative Quotes & HSN/GST Engine (Proposal 010)
-- 
-- Architecture v2.0 Conformance:
-- - Strict HOME DELIVERY ONLY. Store pickup is completely prohibited.
-- - No silent business defaults (delivery fee, ETA, auto-enable, tax inclusion, rates).
-- - Versioned, immutable store delivery policies (UNCONFIGURED, ACTIVE, SUSPENDED).
-- - Precedence: PIN override > Zone override > Base fee.
-- - Marketplace-style Indian GST calculation engine:
--     * Distinguishes GSTIN (seller registration) and HSN (product classification).
--     * Seller tax profiles with state jurisdiction and GSTIN checksum validation.
--     * HSN rate rules with effective dates and per-piece sale-value slabs
--       (e.g., Chapters 61/62: <= ₹2,500/piece -> 5%, > ₹2,500/piece -> 18%).
--     * Intra-state (CGST + SGST) vs Inter-state (IGST) allocation.
--     * Verified inclusive, exclusive, and exempt price handling.
--     * Deterministic integer paise arithmetic; zero double-taxation.
-- - Security call-chain: Public SECURITY INVOKER wrappers calling narrow
--   SECURITY DEFINER functions in checkout_private with profile row-level locking.
-- - Request idempotency with mandatory client request_id and canonical fingerprint.
-- - Complete invalidation on cart, address, catalog, stock, policy, or tax drift.
-- - Authoritative totals only in READY state; null payable_total_paise in non-READY.
-- ============================================================================

create schema if not exists checkout_private;
revoke all on schema checkout_private from public, anon, authenticated;
grant usage on schema checkout_private to authenticated;

-- ----------------------------------------------------------------------------
-- 1. Store Delivery Policies (Versioned & Immutable)
-- ----------------------------------------------------------------------------
create table public.store_delivery_policies (
  id uuid primary key default gen_random_uuid(),
  store_id text not null references public.stores(id) on delete cascade,
  revision bigint not null default 1 check (revision > 0),
  is_current boolean not null default false,
  status text not null check (status in ('UNCONFIGURED', 'ACTIVE', 'SUSPENDED')),
  coverage_mode text not null check (coverage_mode in ('EXPLICIT_PIN_ALLOWLIST', 'POLICY_NOT_READY', 'SUSPENDED')),
  base_fee_paise bigint check (base_fee_paise is null or base_fee_paise >= 0),
  min_order_paise bigint check (min_order_paise is null or min_order_paise >= 0),
  free_delivery_threshold_paise bigint check (free_delivery_threshold_paise is null or free_delivery_threshold_paise >= 0),
  quote_validity_seconds integer not null check (quote_validity_seconds between 60 and 86400),
  approval_notes text,
  created_at timestamptz not null default now(),
  constraint store_delivery_policies_active_coverage_check
    check (status <> 'ACTIVE' or coverage_mode = 'EXPLICIT_PIN_ALLOWLIST'),
  unique (store_id, revision)
);
create unique index store_delivery_policies_current_idx
  on public.store_delivery_policies (store_id)
  where is_current;

-- ----------------------------------------------------------------------------
-- 2. Store Delivery Zones
-- ----------------------------------------------------------------------------
create table public.store_delivery_zones (
  id uuid primary key default gen_random_uuid(),
  policy_id uuid not null references public.store_delivery_policies(id) on delete cascade,
  code text not null check (code ~ '^[a-z0-9_-]+$'),
  name text not null check (char_length(btrim(name)) between 1 and 80),
  fee_override_paise bigint check (fee_override_paise is null or fee_override_paise >= 0),
  is_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  unique (policy_id, code)
);

-- ----------------------------------------------------------------------------
-- 3. Store Serviceable PIN Codes
-- ----------------------------------------------------------------------------
create table public.store_serviceable_pincodes (
  policy_id uuid not null references public.store_delivery_policies(id) on delete cascade,
  postal_code text not null check (postal_code ~ '^[1-9][0-9]{5}$'),
  zone_id uuid references public.store_delivery_zones(id) on delete set null,
  fee_override_paise bigint check (fee_override_paise is null or fee_override_paise >= 0),
  destination_state_code char(2) not null check (destination_state_code ~ '^[0-9]{2}$'),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (policy_id, postal_code)
);
create index store_serviceable_pincodes_lookup_idx
  on public.store_serviceable_pincodes (postal_code, policy_id)
  where is_active;

-- ----------------------------------------------------------------------------
-- 4. Store Tax Profiles
-- ----------------------------------------------------------------------------
create table public.store_tax_profiles (
  id uuid primary key default gen_random_uuid(),
  store_id text not null references public.stores(id) on delete cascade,
  revision bigint not null default 1 check (revision > 0),
  is_current boolean not null default false,
  legal_name text not null check (char_length(btrim(legal_name)) between 1 and 200),
  trade_name text check (trade_name is null or char_length(btrim(trade_name)) between 1 and 200),
  gstin text check (gstin is null or gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$'),
  gst_registered boolean not null default true,
  seller_state_code char(2) not null check (seller_state_code ~ '^[0-9]{2}$'),
  taxpayer_type text not null default 'regular' check (taxpayer_type in ('regular', 'composition', 'unregistered', 'sez')),
  tax_model text not null check (tax_model in ('inclusive', 'exclusive', 'exempt')),
  delivery_tax_rate_basis_points integer not null check (delivery_tax_rate_basis_points in (0, 500, 1200, 1800, 2800)),
  tax_invoice_eligible boolean not null default true,
  verification_status text not null default 'unverified' check (verification_status in ('unverified', 'verified', 'suspended', 'rejected')),
  verified_at timestamptz,
  verification_source text,
  created_at timestamptz not null default now(),
  unique (store_id, revision)
);
create unique index store_tax_profiles_current_idx
  on public.store_tax_profiles (store_id)
  where is_current;

-- ----------------------------------------------------------------------------
-- 5. HSN Rate Rules (Versioned & Source-Backed Slabs)
-- ----------------------------------------------------------------------------
create table public.hsn_rate_rules (
  id uuid primary key default gen_random_uuid(),
  hsn_code text not null check (hsn_code ~ '^[0-9]{4,8}$'),
  description text not null,
  min_piece_price_paise bigint not null default 0 check (min_piece_price_paise >= 0),
  max_piece_price_paise bigint check (max_piece_price_paise is null or max_piece_price_paise >= min_piece_price_paise),
  rate_basis_points integer not null check (rate_basis_points in (0, 300, 500, 1200, 1800, 2800)),
  effective_from date not null,
  effective_to date check (effective_to is null or effective_to >= effective_from),
  verification_status text not null default 'verified' check (verification_status in ('unverified', 'verified', 'deprecated')),
  source_notification text not null,
  created_at timestamptz not null default now()
);
create index hsn_rate_rules_lookup_idx
  on public.hsn_rate_rules (hsn_code, effective_from, min_piece_price_paise);

-- ----------------------------------------------------------------------------
-- 6. Product Tax Classifications
-- ----------------------------------------------------------------------------
create table public.product_tax_classifications (
  id uuid primary key default gen_random_uuid(),
  product_id text not null references public.products(id) on delete cascade,
  variant_id text,
  hsn_code text not null check (hsn_code ~ '^[0-9]{4,8}$'),
  is_exempt boolean not null default false,
  verification_status text not null default 'unverified' check (verification_status in ('unverified', 'verified', 'rejected')),
  created_at timestamptz not null default now(),
  unique nulls not distinct (product_id, variant_id)
);
create index product_tax_classifications_lookup_idx
  on public.product_tax_classifications (product_id, variant_id);

-- ----------------------------------------------------------------------------
-- 7. Checkout Quotes (Persistent Snapshots)
-- ----------------------------------------------------------------------------
create table public.checkout_quotes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  canonical_fingerprint text not null,
  store_id text not null references public.stores(id),
  -- Retain request binding after address deletion; ownership is checked at issuance.
  address_id uuid not null,
  destination_postal_code text not null check (destination_postal_code ~ '^[1-9][0-9]{5}$'),
  destination_state_code char(2) not null check (destination_state_code ~ '^[0-9]{2}$'),
  seller_state_code char(2) not null check (seller_state_code ~ '^[0-9]{2}$'),
  is_interstate boolean not null,
  status text not null check (status in (
    'READY',
    'ADDRESS_REQUIRED',
    'CART_EMPTY',
    'DELIVERY_UNAVAILABLE',
    'DELIVERY_POLICY_UNAVAILABLE',
    'MINIMUM_ORDER_NOT_MET',
    'STOCK_CHANGED',
    'PRICE_CHANGED',
    'TAX_CONFIGURATION_INCOMPLETE',
    'CHARGES_CONFIGURATION_INCOMPLETE',
    'QUOTE_EXPIRED',
    'QUOTE_INVALIDATED',
    'QUOTE_UNAVAILABLE',
    'REQUEST_CONFLICT',
    'RETRYABLE_CONFLICT',
    'UNAUTHORIZED'
  )),
  reason_code text,
  reason text,
  currency text not null default 'INR' check (currency = 'INR'),
  subtotal_paise bigint not null check (subtotal_paise >= 0),
  delivery_fee_paise bigint check (delivery_fee_paise is null or delivery_fee_paise >= 0),
  delivery_fee_discount_paise bigint not null default 0 check (delivery_fee_discount_paise >= 0),
  delivery_fee_waiver_reason text check (delivery_fee_waiver_reason is null or delivery_fee_waiver_reason in ('EXPLICIT_ZERO', 'THRESHOLD_WAIVER')),
  tax_included_in_subtotal_paise bigint not null default 0 check (tax_included_in_subtotal_paise >= 0),
  added_goods_tax_paise bigint not null default 0 check (added_goods_tax_paise >= 0),
  cgst_paise bigint not null default 0 check (cgst_paise >= 0),
  sgst_paise bigint not null default 0 check (sgst_paise >= 0),
  igst_paise bigint not null default 0 check (igst_paise >= 0),
  delivery_tax_paise bigint not null default 0 check (delivery_tax_paise >= 0),
  delivery_cgst_paise bigint not null default 0 check (delivery_cgst_paise >= 0),
  delivery_sgst_paise bigint not null default 0 check (delivery_sgst_paise >= 0),
  delivery_igst_paise bigint not null default 0 check (delivery_igst_paise >= 0),
  other_charges_paise bigint not null default 0 check (other_charges_paise >= 0),
  discount_paise bigint not null default 0 check (discount_paise >= 0),
  total_payable_paise bigint check (total_payable_paise is null or total_payable_paise >= 0),
  policy_id uuid references public.store_delivery_policies(id),
  policy_revision bigint,
  tax_profile_id uuid references public.store_tax_profiles(id),
  tax_profile_revision bigint,
  quote_payload jsonb not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  superseded_at timestamptz,
  unique (user_id, request_id)
);
create unique index checkout_quotes_current_user_store_idx
  on public.checkout_quotes (user_id, store_id)
  where superseded_at is null;
create index checkout_quotes_lookup_idx
  on public.checkout_quotes (user_id, store_id, expires_at);

-- ----------------------------------------------------------------------------
-- 8. Checkout Quote Lines (Immutable Item Snapshot)
-- ----------------------------------------------------------------------------
create table public.checkout_quote_lines (
  id uuid primary key default gen_random_uuid(),
  quote_id uuid not null references public.checkout_quotes(id) on delete cascade,
  product_id text not null,
  variant_id text,
  offer_id text not null,
  hsn_code text not null check (hsn_code ~ '^[0-9]{4,8}$'),
  quantity integer not null check (quantity between 1 and 10),
  unit_price_paise bigint not null check (unit_price_paise > 0),
  line_total_paise bigint not null check (line_total_paise > 0),
  tax_rate_basis_points integer not null check (tax_rate_basis_points in (0, 300, 500, 1200, 1800, 2800)),
  is_tax_inclusive boolean not null,
  taxable_value_paise bigint not null check (taxable_value_paise >= 0),
  tax_paise bigint not null check (tax_paise >= 0),
  cgst_paise bigint not null default 0 check (cgst_paise >= 0),
  sgst_paise bigint not null default 0 check (sgst_paise >= 0),
  igst_paise bigint not null default 0 check (igst_paise >= 0),
  created_at timestamptz not null default now()
);
create index checkout_quote_lines_quote_idx on public.checkout_quote_lines(quote_id);

-- ----------------------------------------------------------------------------
-- 9. Row Level Security & Hardening
-- ----------------------------------------------------------------------------
alter table public.store_delivery_policies enable row level security;
alter table public.store_delivery_zones enable row level security;
alter table public.store_serviceable_pincodes enable row level security;
alter table public.store_tax_profiles enable row level security;
alter table public.hsn_rate_rules enable row level security;
alter table public.product_tax_classifications enable row level security;
alter table public.checkout_quotes enable row level security;
alter table public.checkout_quote_lines enable row level security;

-- Revoke client direct access on all delivery/tax configuration and quote tables.
-- Delivery and tax configuration tables are evaluated exclusively via guarded quote RPCs.
revoke all on public.store_delivery_policies, public.store_delivery_zones,
  public.store_serviceable_pincodes, public.store_tax_profiles,
  public.hsn_rate_rules, public.product_tax_classifications,
  public.checkout_quotes, public.checkout_quote_lines
  from public, anon, authenticated;

-- Quotes: authenticated customers SELECT own quotes only
grant select on public.checkout_quotes, public.checkout_quote_lines to authenticated;
create policy checkout_quotes_select_own on public.checkout_quotes
  for select to authenticated using ((select auth.uid()) = user_id);
create policy checkout_quote_lines_select_own on public.checkout_quote_lines
  for select to authenticated using (
    exists (
      select 1 from public.checkout_quotes q
      where q.id = quote_id and q.user_id = (select auth.uid())
    )
  );

-- ----------------------------------------------------------------------------
-- 10. Private Helpers in checkout_private
-- ----------------------------------------------------------------------------

-- Private monotonic tombstones, not customer data or a new public business table.
-- Coarse catalog/config epochs deliberately invalidate conservatively. Per-user
-- cart/address epochs preserve customer isolation and cover insert/delete ABA.
create table checkout_private.dependency_revisions (
  scope text not null,
  scope_id text not null,
  revision bigint not null default 0 check (revision >= 0),
  primary key (scope, scope_id)
);
alter table checkout_private.dependency_revisions enable row level security;
revoke all on checkout_private.dependency_revisions from public, anon, authenticated;
insert into checkout_private.dependency_revisions(scope,scope_id)
values ('catalog','*'),('configuration','*');

create function checkout_private.bump_dependency() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_scope text:=TG_ARGV[0]; v_ids text[]; v_id text;
begin
  -- RPC timestamp refreshes and unchanged values do not invalidate a quote.
  if TG_OP='UPDATE' and (to_jsonb(OLD)-'updated_at'-'created_at') =
      (to_jsonb(NEW)-'updated_at'-'created_at') then return null; end if;
  if v_scope in ('cart','address') then
    if TG_OP='INSERT' then v_ids:=array[NEW.user_id::text];
    elsif TG_OP='DELETE' then v_ids:=array[OLD.user_id::text];
    else v_ids:=array[OLD.user_id::text,NEW.user_id::text]; end if;
  else v_ids:=array['*']; end if;
  for v_id in select distinct x from unnest(v_ids) as t(x) order by x loop
    insert into checkout_private.dependency_revisions as r(scope,scope_id,revision)
    values(v_scope,v_id,1) on conflict(scope,scope_id)
    do update set revision=r.revision+1;
  end loop;
  return null;
end $$;
revoke all on function checkout_private.bump_dependency() from public,anon,authenticated;

-- AFTER ROW bumps serialize at commit against quote revision SHARE locks.
-- Source reads take no source row locks, so a writer blocked in its trigger
-- remains invisible; a quote linearizes before that writer commits. Keep the
-- existing008/009 owner-profile-first RPC order; no global BEFORE-write lock.
create trigger checkout_revision_cart after insert or update or delete on public.customer_carts
for each row execute function checkout_private.bump_dependency('cart');
create trigger checkout_revision_lines after insert or update or delete on public.cart_lines
for each row execute function checkout_private.bump_dependency('cart');
create trigger checkout_revision_address after insert or update or delete on public.customer_addresses
for each row execute function checkout_private.bump_dependency('address');
create trigger checkout_revision_stores after insert or update or delete on public.stores
for each row execute function checkout_private.bump_dependency('catalog');
create trigger checkout_revision_products after insert or update or delete on public.products
for each row execute function checkout_private.bump_dependency('catalog');
create trigger checkout_revision_product_offers after insert or update or delete on public.product_offers
for each row execute function checkout_private.bump_dependency('catalog');
create trigger checkout_revision_product_variants after insert or update or delete on public.product_variants
for each row execute function checkout_private.bump_dependency('catalog');
create trigger checkout_revision_offer_variant_stock after insert or update or delete on public.offer_variant_stock
for each row execute function checkout_private.bump_dependency('catalog');
create trigger checkout_revision_store_delivery_policies after insert or update or delete on public.store_delivery_policies
for each row execute function checkout_private.bump_dependency('configuration');
create trigger checkout_revision_store_delivery_zones after insert or update or delete on public.store_delivery_zones
for each row execute function checkout_private.bump_dependency('configuration');
create trigger checkout_revision_store_serviceable_pincodes after insert or update or delete on public.store_serviceable_pincodes
for each row execute function checkout_private.bump_dependency('configuration');
create trigger checkout_revision_store_tax_profiles after insert or update or delete on public.store_tax_profiles
for each row execute function checkout_private.bump_dependency('configuration');
create trigger checkout_revision_hsn_rate_rules after insert or update or delete on public.hsn_rate_rules
for each row execute function checkout_private.bump_dependency('configuration');
create trigger checkout_revision_product_tax_classifications after insert or update or delete on public.product_tax_classifications
for each row execute function checkout_private.bump_dependency('configuration');

create function checkout_private.request_fingerprint(p_user uuid,p_store text,p_address uuid)
returns text language plpgsql security definer set search_path='' as $$
declare v_revisions jsonb; v_cart jsonb; v_address jsonb;
begin
  insert into checkout_private.dependency_revisions(scope,scope_id)
  values('address',p_user::text),('cart',p_user::text)
  on conflict(scope,scope_id) do nothing;
  -- Ordered locks are held to transaction end. All calls follow lock_owner().
  perform 1 from checkout_private.dependency_revisions
  where (scope in ('catalog','configuration') and scope_id='*')
     or (scope in ('cart','address') and scope_id=p_user::text)
  order by scope,scope_id for share;
  select jsonb_agg(jsonb_build_array(scope,scope_id,revision) order by scope,scope_id)
  into v_revisions from checkout_private.dependency_revisions
  where (scope in ('catalog','configuration') and scope_id='*')
     or (scope in ('cart','address') and scope_id=p_user::text);
  select coalesce(jsonb_agg(jsonb_build_object('cart_id',c.id,'line',to_jsonb(l)-'created_at'-'updated_at') order by l.id),'[]'::jsonb)
  into v_cart from public.customer_carts c left join public.cart_lines l on l.cart_id=c.id and l.user_id=p_user
  where c.user_id=p_user and c.store_id=p_store;
  select to_jsonb(a)-'created_at'-'updated_at' into v_address
  from public.customer_addresses a where a.id=p_address and a.user_id=p_user;
  -- Built-in SHA256 needs no extension/package. JSONB avoids concatenation
  -- ambiguities; date is included because effective HSN rules are date-based.
  return encode(sha256(convert_to(jsonb_build_object('version',1,'user',p_user,
    'store',p_store,'address_id',p_address,'address',v_address,'cart',v_cart,
    'revisions',v_revisions,'evaluation_date',current_date)::text,'UTF8')),'hex');
end $$;
revoke all on function checkout_private.request_fingerprint(uuid,text,uuid) from public,anon,authenticated;

-- Lock customer profile row (serializes concurrent checkout sessions for user)
create function checkout_private.lock_owner() returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception 'Sign in to generate a checkout quote' using errcode = '42501';
  end if;
  perform 1 from public.profiles where id = v_user for update;
  if not found then
    raise exception 'Customer profile is unavailable' using errcode = '42501';
  end if;
  return v_user;
end $$;

-- GSTIN Checksum Validation Function (Luhn mod 36 algorithm per GSTN spec)
create function checkout_private.validate_gstin(p_gstin text) returns boolean
language plpgsql immutable security definer set search_path = '' as $$
declare
  v_chars text := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  v_sum integer := 0;
  v_factor integer;
  v_code_point integer;
  v_digit integer;
  v_rem integer;
  v_check integer;
  v_expected char;
  i integer;
begin
  if p_gstin is null or p_gstin !~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$' then
    return false;
  end if;

  for i in 1..14 loop
    v_code_point := strpos(v_chars, substring(p_gstin from i for 1)) - 1;
    v_factor := case when (i % 2) = 1 then 1 else 2 end;
    v_digit := v_code_point * v_factor;
    v_sum := v_sum + (v_digit / 36) + (v_digit % 36);
  end loop;

  v_rem := v_sum % 36;
  v_check := (36 - v_rem) % 36;
  v_expected := substring(v_chars from (v_check + 1) for 1);

  return substring(p_gstin from 15 for 1) = v_expected;
end $$;

-- Resolve applicable HSN rate rule based on HSN code and per-piece unit price
create function checkout_private.resolve_hsn_rate(
  p_hsn text,
  p_piece_price_paise bigint,
  p_eval_date date default current_date
) returns table (
  rule_id uuid,
  hsn_code text,
  rate_basis_points integer,
  description text,
  source_notification text
)
language plpgsql stable security definer set search_path = '' as $$
begin
  return query
  select
    r.id,
    r.hsn_code,
    r.rate_basis_points,
    r.description,
    r.source_notification
  from public.hsn_rate_rules r
  where r.hsn_code = p_hsn
    and r.verification_status = 'verified'
    and p_piece_price_paise >= r.min_piece_price_paise
    and (r.max_piece_price_paise is null or p_piece_price_paise <= r.max_piece_price_paise)
    and p_eval_date >= r.effective_from
    and (r.effective_to is null or p_eval_date <= r.effective_to)
  order by r.min_piece_price_paise desc
  limit 1;
end $$;

-- Calculate line tax with exact integer paise arithmetic and state allocation
create function checkout_private.calculate_line_tax(
  p_unit_price_paise bigint,
  p_quantity integer,
  p_rate_basis_points integer,
  p_tax_model text,
  p_is_interstate boolean
) returns table (
  taxable_value_paise bigint,
  tax_paise bigint,
  cgst_paise bigint,
  sgst_paise bigint,
  igst_paise bigint
)
language plpgsql immutable security definer set search_path = '' as $$
declare
  v_line_total bigint := p_unit_price_paise * p_quantity;
  v_taxable_value bigint;
  v_tax bigint;
  v_cgst bigint := 0;
  v_sgst bigint := 0;
  v_igst bigint := 0;
begin
  if p_tax_model = 'exempt' or p_rate_basis_points = 0 then
    v_taxable_value := v_line_total;
    v_tax := 0;
  elsif p_tax_model = 'inclusive' then
    -- Tax included in selling price: Taxable = round(Total * 10000 / (10000 + Rate))
    v_taxable_value := round((v_line_total * 10000)::numeric / (10000 + p_rate_basis_points));
    v_tax := v_line_total - v_taxable_value;
  elsif p_tax_model = 'exclusive' then
    -- Tax added on top of selling price: Taxable = Total, Tax = round(Total * Rate / 10000)
    v_taxable_value := v_line_total;
    v_tax := round((v_line_total * p_rate_basis_points)::numeric / 10000);
  else
    raise exception 'Unsupported tax model: %', p_tax_model;
  end if;

  if v_tax > 0 then
    if p_is_interstate then
      v_igst := v_tax;
    else
      v_cgst := round(v_tax::numeric / 2);
      v_sgst := v_tax - v_cgst; -- Deterministic odd-paise remainder allocation
    end if;
  end if;

  return query select v_taxable_value, v_tax, v_cgst, v_sgst, v_igst;
end $$;

-- Revoke direct execute on internal helper routines
revoke all on function checkout_private.lock_owner() from public, anon, authenticated;
revoke all on function checkout_private.validate_gstin(text) from public, anon, authenticated;
revoke all on function checkout_private.resolve_hsn_rate(text, bigint, date) from public, anon, authenticated;
revoke all on function checkout_private.calculate_line_tax(bigint, integer, integer, text, boolean) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 11. Privileged Entry Functions in checkout_private
-- ----------------------------------------------------------------------------

create function checkout_private.quote_owned(
  p_store_id text,
  p_address_id uuid,
  p_request_id uuid
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid;
  v_existing record;
  v_address record;
  v_store record;
  v_policy record;
  v_pincode record;
  v_tax_profile record;
  v_cart_id uuid;
  v_cart_fingerprint text := '';
  v_subtotal bigint := 0;
  v_line_record record;
  v_item_status jsonb;
  v_item_price bigint;
  v_hsn text;
  v_is_exempt boolean := false;
  v_line_tax_model text;
  v_hsn_rule record;
  v_line_tax record;
  v_is_interstate boolean;
  v_tax_included_subtotal bigint := 0;
  v_added_goods_tax bigint := 0;
  v_goods_cgst bigint := 0;
  v_goods_sgst bigint := 0;
  v_goods_igst bigint := 0;
  v_delivery_fee bigint := null;
  v_delivery_discount bigint := 0;
  v_delivery_waiver_reason text := null;
  v_delivery_tax bigint := 0;
  v_delivery_cgst bigint := 0;
  v_delivery_sgst bigint := 0;
  v_delivery_igst bigint := 0;
  v_total_payable bigint := null;
  v_quote_id uuid := gen_random_uuid();
  v_expires_at timestamptz;
  v_payload jsonb;
  v_lines_data jsonb := '[]'::jsonb;
  v_affected_items jsonb := '[]'::jsonb;
  v_line_snapshot record;
  v_eval_date date := current_date;
  v_created_at timestamptz;
begin
  if p_request_id is null then
    raise exception 'A client-generated request UUID is required' using errcode = '22023';
  end if;

  v_user := checkout_private.lock_owner();

  v_cart_fingerprint := checkout_private.request_fingerprint(v_user,p_store_id,p_address_id);

  -- 1. Bind retained requests to canonical inputs AND monotonic dependencies.
  select * into v_existing from public.checkout_quotes
  where user_id = v_user and request_id = p_request_id;
  if found then
    if v_existing.store_id is distinct from p_store_id
       or v_existing.address_id is distinct from p_address_id
       or v_existing.canonical_fingerprint is distinct from v_cart_fingerprint then
      return jsonb_build_object('contract_version',1,'status','REQUEST_CONFLICT',
        'reason_code','REQUEST_CONFLICT','reason','Checkout details changed. Refresh the quote.',
        'retryable',false,'correlation_id',v_existing.id,'server_time',clock_timestamp(),
        'store_id',p_store_id,'address_id',p_address_id,'currency','INR','payable_total_paise',null);
    end if;
    -- Revalidate expiry, supersession and all revisions; never extend TTL.
    return checkout_private.status_owned(v_existing.id);
  end if;

  -- 2. Address Validation
  if p_address_id is null then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'ADDRESS_REQUIRED',
      'reason_code', 'ADDRESS_REQUIRED',
      'reason', 'Choose a saved delivery address.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', null,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  select * into v_address from public.customer_addresses
  where id = p_address_id and user_id = v_user;
  if not found then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'ADDRESS_REQUIRED',
      'reason_code', 'ADDRESS_UNAVAILABLE',
      'reason', 'Selected delivery address is unavailable.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  if v_address.postal_code !~ '^[1-9][0-9]{5}$' then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'ADDRESS_REQUIRED',
      'reason_code', 'INVALID_POSTAL_CODE',
      'reason', 'Invalid delivery postal code.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- 3. Store Validation
  select * into v_store from public.stores where id = p_store_id;
  if not found or v_store.status <> 'approved' then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'DELIVERY_UNAVAILABLE',
      'reason_code', 'STORE_UNAVAILABLE',
      'reason', 'Store is currently unavailable for home delivery.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- 4. Cart Validation & Revalidation
  select id into v_cart_id from public.customer_carts
  where user_id = v_user and store_id = p_store_id;
  if not found then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'CART_EMPTY',
      'reason_code', 'CART_EMPTY',
      'reason', 'Review your Cart.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- Check lines and availability
  for v_line_record in (
    select cl.*, p.name as product_name
    from public.cart_lines cl
    join public.products p on p.id = cl.product_id
    where cl.cart_id = v_cart_id and cl.user_id = v_user
    order by cl.created_at, cl.id
  ) loop
    v_item_status := cart_private.item_status(
      v_line_record.offer_id,
      v_line_record.variant_id,
      v_line_record.quantity
    );

    -- Match008's saved-cart boundary: a moved offer cannot be quoted under
    -- the old store, and catalog identity must agree with the saved line.
    if v_item_status->>'store_id' is distinct from p_store_id
       or v_item_status->>'product_id' is distinct from v_line_record.product_id then
      v_item_status:=v_item_status || jsonb_build_object('availability','UNAVAILABLE',
        'availability_issue','Saved item is no longer available at this store.',
        'unit_price_paise',null,'price_paise',null);
    end if;

    if (v_item_status->>'availability') <> 'AVAILABLE' then
      v_affected_items := v_affected_items || jsonb_build_object(
        'product_id', v_line_record.product_id,
        'variant_id', v_line_record.variant_id,
        'product_name', v_line_record.product_name,
        'requested_quantity', v_line_record.quantity,
        'reason', v_item_status->>'availability_issue'
      );
    end if;

    v_item_price := coalesce((v_item_status->>'unit_price_paise')::bigint, (v_item_status->>'price_paise')::bigint);
    if v_item_price is not null and v_item_price <> v_line_record.observed_price_paise then
      v_affected_items := v_affected_items || jsonb_build_object(
        'product_id', v_line_record.product_id,
        'variant_id', v_line_record.variant_id,
        'observed_price_paise', v_line_record.observed_price_paise,
        'current_price_paise', v_item_price
      );
    end if;

    if v_item_price is not null then
      v_subtotal := v_subtotal + (v_item_price * v_line_record.quantity);

    end if;
  end loop;

  if jsonb_array_length(v_affected_items) > 0 then
    -- Check if any is stock/availability change vs price change
    if exists (select 1 from jsonb_array_elements(v_affected_items) item where item ? 'reason') then
      return jsonb_build_object(
        'contract_version', 1,
        'status', 'STOCK_CHANGED',
        'reason_code', 'STOCK_CHANGED',
        'reason', 'Availability changed. Review your Cart.',
        'retryable', false,
        'correlation_id', gen_random_uuid(),
        'server_time', clock_timestamp(),
        'store_id', p_store_id,
        'address_id', p_address_id,
        'currency', 'INR',
        'affected_items', v_affected_items,
        'payable_total_paise', null
      );
    else
      return jsonb_build_object(
        'contract_version', 1,
        'status', 'PRICE_CHANGED',
        'reason_code', 'PRICE_CHANGED',
        'reason', 'Prices changed. Review your Cart.',
        'retryable', false,
        'correlation_id', gen_random_uuid(),
        'server_time', clock_timestamp(),
        'store_id', p_store_id,
        'address_id', p_address_id,
        'currency', 'INR',
        'affected_items', v_affected_items,
        'payable_total_paise', null
      );
    end if;
  end if;

  if v_subtotal = 0 then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'CART_EMPTY',
      'reason_code', 'CART_EMPTY',
      'reason', 'Review your Cart.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- 5. Delivery Policy Evaluation
  select * into v_policy from public.store_delivery_policies
  where store_id = p_store_id and is_current;
  if not found or v_policy.status = 'UNCONFIGURED' then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'DELIVERY_POLICY_UNAVAILABLE',
      'reason_code', 'DELIVERY_POLICY_UNAVAILABLE',
      'reason', 'Delivery details are not available yet.',
      'retryable', true,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  if v_policy.status = 'SUSPENDED' or v_policy.coverage_mode = 'SUSPENDED' then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'DELIVERY_UNAVAILABLE',
      'reason_code', 'DELIVERY_SUSPENDED',
      'reason', 'Delivery is unavailable for this address.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  if v_policy.status <> 'ACTIVE' or v_policy.coverage_mode <> 'EXPLICIT_PIN_ALLOWLIST' then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'DELIVERY_POLICY_UNAVAILABLE',
      'reason_code', 'DELIVERY_POLICY_UNAVAILABLE',
      'reason', 'Delivery details are not available yet.',
      'retryable', true,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- Match serviceable PIN code under current policy
  select * into v_pincode from public.store_serviceable_pincodes
  where policy_id = v_policy.id and postal_code = v_address.postal_code and is_active;
  if not found then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'DELIVERY_UNAVAILABLE',
      'reason_code', 'COVERAGE_UNAVAILABLE',
      'reason', 'Delivery is unavailable for this address.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- Check Minimum Order Requirement
  if v_policy.min_order_paise is not null and v_subtotal < v_policy.min_order_paise then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'MINIMUM_ORDER_NOT_MET',
      'reason_code', 'MINIMUM_ORDER_NOT_MET',
      'reason', 'This store''s delivery minimum is not met.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'min_order_paise', v_policy.min_order_paise,
      'current_subtotal_paise', v_subtotal,
      'shortfall_paise', v_policy.min_order_paise - v_subtotal,
      'payable_total_paise', null
    );
  end if;

  -- Fee resolution precedence: PIN override > Zone override > Base fee
  if v_pincode.fee_override_paise is not null then
    v_delivery_fee := v_pincode.fee_override_paise;
  elsif v_pincode.zone_id is not null then
    select fee_override_paise into v_delivery_fee from public.store_delivery_zones
    where id = v_pincode.zone_id and policy_id = v_policy.id and is_enabled;
  end if;

  if v_delivery_fee is null then
    v_delivery_fee := v_policy.base_fee_paise;
  end if;

  if v_delivery_fee is null then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'DELIVERY_POLICY_UNAVAILABLE',
      'reason_code', 'DELIVERY_FEE_UNCONFIGURED',
      'reason', 'Delivery details are not available yet.',
      'retryable', true,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  if v_delivery_fee = 0 then
    v_delivery_waiver_reason := 'EXPLICIT_ZERO';
  end if;

  -- Free Delivery Threshold Evaluation
  if v_policy.free_delivery_threshold_paise is not null and v_subtotal >= v_policy.free_delivery_threshold_paise then
    v_delivery_discount := v_delivery_fee;
    v_delivery_fee := 0;
    v_delivery_waiver_reason := 'THRESHOLD_WAIVER';
  end if;

  -- 6. Store Tax Profile & Jurisdiction Evaluation
  select * into v_tax_profile from public.store_tax_profiles
  where store_id = p_store_id and is_current;
  if not found or v_tax_profile.verification_status <> 'verified' then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'TAX_CONFIGURATION_INCOMPLETE',
      'reason_code', 'TAX_PROFILE_UNVERIFIED',
      'reason', 'Tax details are not available yet.',
      'retryable', true,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- Validate GSTIN if registered
  if v_tax_profile.gst_registered and not checkout_private.validate_gstin(v_tax_profile.gstin) then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'TAX_CONFIGURATION_INCOMPLETE',
      'reason_code', 'INVALID_SELLER_GSTIN',
      'reason', 'Tax details are not available yet.',
      'retryable', true,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  -- Destination state code must come from verified serviceable pincode mapping
  if v_pincode.destination_state_code is null or v_pincode.destination_state_code !~ '^[0-9]{2}$' then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'TAX_CONFIGURATION_INCOMPLETE',
      'reason_code', 'UNKNOWN_DESTINATION_JURISDICTION',
      'reason', 'Tax details are not available yet.',
      'retryable', true,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'store_id', p_store_id,
      'address_id', p_address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  v_is_interstate := (v_tax_profile.seller_state_code <> v_pincode.destination_state_code);

  -- 7. Line-by-Line HSN Tax Calculation
  for v_line_record in (
    select cl.*, p.name as product_name
    from public.cart_lines cl
    join public.products p on p.id = cl.product_id
    where cl.cart_id = v_cart_id and cl.user_id = v_user
    order by cl.created_at, cl.id
  ) loop
    v_item_price := coalesce(
      (cart_private.item_status(v_line_record.offer_id, v_line_record.variant_id, v_line_record.quantity)->>'unit_price_paise')::bigint,
      (cart_private.item_status(v_line_record.offer_id, v_line_record.variant_id, v_line_record.quantity)->>'price_paise')::bigint
    );

    -- Find verified HSN classification: check variant override first, then product level
    select hsn_code, is_exempt into v_hsn, v_is_exempt
    from public.product_tax_classifications
    where product_id = v_line_record.product_id
      and (variant_id = v_line_record.variant_id or variant_id is null)
      and verification_status = 'verified'
    order by variant_id nulls last
    limit 1;

    if v_hsn is null then
      return jsonb_build_object(
        'contract_version', 1,
        'status', 'TAX_CONFIGURATION_INCOMPLETE',
        'reason_code', 'MISSING_HSN_CLASSIFICATION',
        'reason', 'Tax details are not available yet.',
        'retryable', true,
        'correlation_id', gen_random_uuid(),
        'server_time', clock_timestamp(),
        'store_id', p_store_id,
        'address_id', p_address_id,
        'currency', 'INR',
        'product_id', v_line_record.product_id,
        'payable_total_paise', null
      );
    end if;

    -- Resolve rate rule by per-piece price
    select * into v_hsn_rule from checkout_private.resolve_hsn_rate(v_hsn, v_item_price, v_eval_date);
    if v_hsn_rule.rate_basis_points is null then
      return jsonb_build_object(
        'contract_version', 1,
        'status', 'TAX_CONFIGURATION_INCOMPLETE',
        'reason_code', 'MISSING_HSN_RATE_RULE',
        'reason', 'Tax details are not available yet.',
        'retryable', true,
        'correlation_id', gen_random_uuid(),
        'server_time', clock_timestamp(),
        'store_id', p_store_id,
        'address_id', p_address_id,
        'currency', 'INR',
        'hsn_code', v_hsn,
        'payable_total_paise', null
      );
    end if;

    v_line_tax_model := case when v_is_exempt then 'exempt' else v_tax_profile.tax_model end;

    -- Calculate line tax
    select * into v_line_tax from checkout_private.calculate_line_tax(
      v_item_price,
      v_line_record.quantity,
      case when v_is_exempt then 0 else v_hsn_rule.rate_basis_points end,
      v_line_tax_model,
      v_is_interstate
    );

    if v_line_tax_model = 'inclusive' then
      v_tax_included_subtotal := v_tax_included_subtotal + v_line_tax.tax_paise;
    elsif v_line_tax_model = 'exclusive' then
      v_added_goods_tax := v_added_goods_tax + v_line_tax.tax_paise;
    end if;

    v_goods_cgst := v_goods_cgst + v_line_tax.cgst_paise;
    v_goods_sgst := v_goods_sgst + v_line_tax.sgst_paise;
    v_goods_igst := v_goods_igst + v_line_tax.igst_paise;

    v_lines_data := v_lines_data || jsonb_build_object(
      'product_id', v_line_record.product_id,
      'variant_id', v_line_record.variant_id,
      'offer_id', v_line_record.offer_id,
      'hsn_code', v_hsn,
      'quantity', v_line_record.quantity,
      'unit_price_paise', v_item_price,
      'line_total_paise', v_item_price * v_line_record.quantity,
      'tax_rate_basis_points', v_hsn_rule.rate_basis_points,
      'is_tax_inclusive', (v_tax_profile.tax_model = 'inclusive'),
      'taxable_value_paise', v_line_tax.taxable_value_paise,
      'tax_paise', v_line_tax.tax_paise,
      'cgst_paise', v_line_tax.cgst_paise,
      'sgst_paise', v_line_tax.sgst_paise,
      'igst_paise', v_line_tax.igst_paise
    );
  end loop;

  -- 8. Delivery Service Tax Calculation
  if v_delivery_fee > 0 and v_tax_profile.delivery_tax_rate_basis_points > 0 then
    -- Delivery tax is calculated based on store profile delivery tax rate
    if v_tax_profile.tax_model = 'inclusive' then
      -- If delivery fee is inclusive of tax
      v_delivery_tax := v_delivery_fee - round((v_delivery_fee * 10000)::numeric / (10000 + v_tax_profile.delivery_tax_rate_basis_points));
    else
      -- Exclusive: tax added to delivery
      v_delivery_tax := round((v_delivery_fee * v_tax_profile.delivery_tax_rate_basis_points)::numeric / 10000);
    end if;

    if v_is_interstate then
      v_delivery_igst := v_delivery_tax;
    else
      v_delivery_cgst := round(v_delivery_tax::numeric / 2);
      v_delivery_sgst := v_delivery_tax - v_delivery_cgst;
    end if;
  end if;

  -- Final payable calculation
  -- S = subtotal
  -- A = added_goods_tax (0 for inclusive/exempt)
  -- F = delivery_fee
  -- DA = delivery tax added (if exclusive)
  if v_tax_profile.tax_model = 'exclusive' then
    v_total_payable := v_subtotal + v_added_goods_tax + v_delivery_fee + v_delivery_tax;
  else
    v_total_payable := v_subtotal + v_delivery_fee;
  end if;

  -- 9. Persist Quote Snapshot (15 Minutes TTL)
  v_created_at := clock_timestamp();
  v_expires_at := v_created_at + (v_policy.quote_validity_seconds || ' seconds')::interval;

  -- Atomically supersede previous active quote for this user & store
  update public.checkout_quotes
  set superseded_at = clock_timestamp()
  where user_id = v_user and store_id = p_store_id and superseded_at is null;

  v_payload := jsonb_build_object(
    'contract_version', 1,
    'status', 'READY',
    'lifecycle', 'CURRENT',
    'created_at', v_created_at,
    'reason_code', 'READY',
    'reason', 'Delivery quote ready.',
    'retryable', false,
    'correlation_id', v_quote_id,
    'quote_id', v_quote_id,
    'request_id', p_request_id,
    'store_id', p_store_id,
    'address_id', p_address_id,
    'destination_postal_code', v_address.postal_code,
    'destination_state_code', v_pincode.destination_state_code,
    'seller_state_code', v_tax_profile.seller_state_code,
    'is_interstate', v_is_interstate,
    'fulfillment', 'homeDelivery',
    'pricing', jsonb_build_object(
      'currency', 'INR',
      'subtotal_paise', v_subtotal,
      'delivery_fee_paise', v_delivery_fee,
      'delivery_fee_discount_paise', v_delivery_discount,
      'delivery_fee_waiver_reason', v_delivery_waiver_reason,
      'is_free_delivery', (v_delivery_fee = 0 and (v_policy.base_fee_paise > 0 or v_pincode.fee_override_paise > 0)),
      'free_delivery_threshold_paise', v_policy.free_delivery_threshold_paise,
      'tax_model', v_tax_profile.tax_model,
      'tax_included_in_subtotal_paise', v_tax_included_subtotal,
      'added_goods_tax_paise', v_added_goods_tax,
      'cgst_paise', v_goods_cgst,
      'sgst_paise', v_goods_sgst,
      'igst_paise', v_goods_igst,
      'delivery_tax_paise', v_delivery_tax,
      'delivery_cgst_paise', v_delivery_cgst,
      'delivery_sgst_paise', v_delivery_sgst,
      'delivery_igst_paise', v_delivery_igst,
      'total_tax_informational_paise', (v_tax_included_subtotal + v_added_goods_tax + v_delivery_tax),
      'other_charges_paise', 0,
      'discount_paise', 0,
      'total_payable_paise', v_total_payable
    ),
    'delivery_estimate', jsonb_build_object(
      'postal_code', v_address.postal_code
    ),
    'lines', v_lines_data,
    'expires_at', v_expires_at,
    'server_time', clock_timestamp()
  );

  insert into public.checkout_quotes (
    id, user_id, request_id, canonical_fingerprint, store_id, address_id,
    destination_postal_code, destination_state_code, seller_state_code, is_interstate,
    status, reason_code, reason, currency, subtotal_paise, delivery_fee_paise,
    delivery_fee_discount_paise, delivery_fee_waiver_reason, tax_included_in_subtotal_paise,
    added_goods_tax_paise, cgst_paise, sgst_paise, igst_paise, delivery_tax_paise,
    delivery_cgst_paise, delivery_sgst_paise, delivery_igst_paise, other_charges_paise,
    discount_paise, total_payable_paise, policy_id, policy_revision,
    tax_profile_id, tax_profile_revision, quote_payload, created_at, expires_at
  ) values (
    v_quote_id, v_user, p_request_id, v_cart_fingerprint, p_store_id, p_address_id,
    v_address.postal_code, v_pincode.destination_state_code, v_tax_profile.seller_state_code, v_is_interstate,
    'READY', 'READY', 'Delivery quote ready.', 'INR', v_subtotal, v_delivery_fee,
    v_delivery_discount, v_delivery_waiver_reason, v_tax_included_subtotal,
    v_added_goods_tax, v_goods_cgst, v_goods_sgst, v_goods_igst, v_delivery_tax,
    v_delivery_cgst, v_delivery_sgst, v_delivery_igst, 0,
    0, v_total_payable, v_policy.id, v_policy.revision,
    v_tax_profile.id, v_tax_profile.revision, v_payload, v_created_at, v_expires_at
  );

  -- Insert quote line snapshots
  for v_line_snapshot in (select * from jsonb_to_recordset(v_lines_data) as x(
    product_id text,
    variant_id text,
    offer_id text,
    hsn_code text,
    quantity integer,
    unit_price_paise bigint,
    line_total_paise bigint,
    tax_rate_basis_points integer,
    is_tax_inclusive boolean,
    taxable_value_paise bigint,
    tax_paise bigint,
    cgst_paise bigint,
    sgst_paise bigint,
    igst_paise bigint
  )) loop
    insert into public.checkout_quote_lines (
      quote_id, product_id, variant_id, offer_id, hsn_code,
      quantity, unit_price_paise, line_total_paise, tax_rate_basis_points,
      is_tax_inclusive, taxable_value_paise, tax_paise, cgst_paise, sgst_paise, igst_paise
    ) values (
      v_quote_id, v_line_snapshot.product_id, v_line_snapshot.variant_id, v_line_snapshot.offer_id, v_line_snapshot.hsn_code,
      v_line_snapshot.quantity, v_line_snapshot.unit_price_paise, v_line_snapshot.line_total_paise, v_line_snapshot.tax_rate_basis_points,
      v_line_snapshot.is_tax_inclusive, v_line_snapshot.taxable_value_paise, v_line_snapshot.tax_paise, v_line_snapshot.cgst_paise, v_line_snapshot.sgst_paise, v_line_snapshot.igst_paise
    );
  end loop;

  return v_payload;
end $$;

create function checkout_private.status_owned(p_quote_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid;
  v_quote record;
  v_line record;
  v_current_item jsonb;
  v_current_price bigint;
  v_fingerprint text;
  v_server_time timestamptz;
begin
  if p_quote_id is null then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'QUOTE_UNAVAILABLE',
      'reason_code', 'QUOTE_UNAVAILABLE',
      'reason', 'Quote unavailable. Refresh checkout.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'payable_total_paise', null
    );
  end if;

  v_user := checkout_private.lock_owner();

  select * into v_quote from public.checkout_quotes
  where id = p_quote_id and user_id = v_user;
  if not found then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'QUOTE_UNAVAILABLE',
      'reason_code', 'QUOTE_UNAVAILABLE',
      'reason', 'Quote unavailable. Refresh checkout.',
      'retryable', false,
      'correlation_id', gen_random_uuid(),
      'server_time', clock_timestamp(),
      'payable_total_paise', null
    );
  end if;

  if v_quote.expires_at <= clock_timestamp() then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'QUOTE_EXPIRED',
      'reason_code', 'QUOTE_EXPIRED',
      'reason', 'Quote expired. Refresh it.',
      'retryable', false,
      'correlation_id', v_quote.id,
      'server_time', clock_timestamp(),
      'store_id', v_quote.store_id,
      'address_id', v_quote.address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  if v_quote.superseded_at is not null then
    return jsonb_build_object(
      'contract_version', 1,
      'status', 'QUOTE_INVALIDATED',
      'reason_code', 'QUOTE_SUPERSEDED',
      'reason', 'Checkout details changed. Refresh the quote.',
      'retryable', false,
      'correlation_id', v_quote.id,
      'server_time', clock_timestamp(),
      'store_id', v_quote.store_id,
      'address_id', v_quote.address_id,
      'currency', 'INR',
      'payable_total_paise', null
    );
  end if;

  v_fingerprint:=checkout_private.request_fingerprint(v_user,v_quote.store_id,v_quote.address_id);

  -- Preserve useful current STOCK_CHANGED/PRICE_CHANGED statuses before the
  -- general revision invalidation, while ABA still fails the fingerprint check.
  -- Revalidate catalog prices and stock for quote lines
  for v_line in (select * from public.checkout_quote_lines where quote_id = p_quote_id) loop
    v_current_item := cart_private.item_status(v_line.offer_id, v_line.variant_id, v_line.quantity);
    if (v_current_item->>'availability') <> 'AVAILABLE' then
      update public.checkout_quotes set superseded_at = clock_timestamp() where id = p_quote_id;
      return jsonb_build_object(
        'contract_version', 1,
        'status', 'STOCK_CHANGED',
        'reason_code', 'STOCK_CHANGED',
        'reason', 'Availability changed. Review your Cart.',
        'retryable', false,
        'correlation_id', v_quote.id,
        'server_time', clock_timestamp(),
        'store_id', v_quote.store_id,
        'address_id', v_quote.address_id,
        'currency', 'INR',
        'payable_total_paise', null
      );
    end if;

    v_current_price := coalesce((v_current_item->>'unit_price_paise')::bigint, (v_current_item->>'price_paise')::bigint);
    if v_current_price is not null and v_current_price <> v_line.unit_price_paise then
      update public.checkout_quotes set superseded_at = clock_timestamp() where id = p_quote_id;
      return jsonb_build_object(
        'contract_version', 1,
        'status', 'PRICE_CHANGED',
        'reason_code', 'PRICE_CHANGED',
        'reason', 'Prices changed. Review your Cart.',
        'retryable', false,
        'correlation_id', v_quote.id,
        'server_time', clock_timestamp(),
        'store_id', v_quote.store_id,
        'address_id', v_quote.address_id,
        'currency', 'INR',
        'payable_total_paise', null
      );
    end if;
  end loop;

  if v_fingerprint is distinct from v_quote.canonical_fingerprint then
    update public.checkout_quotes set superseded_at=clock_timestamp() where id=p_quote_id;
    return jsonb_build_object('contract_version',1,'status','QUOTE_INVALIDATED',
      'reason_code','DEPENDENCIES_CHANGED','reason','Checkout details changed. Refresh the quote.',
      'retryable',false,'correlation_id',v_quote.id,'server_time',clock_timestamp(),
      'store_id',v_quote.store_id,'address_id',v_quote.address_id,'currency','INR','payable_total_paise',null);
  end if;
  -- Revision acquisition can wait past TTL even if a writer rolls back.
  -- Recheck the server clock after every potentially blocking validation.
  v_server_time:=clock_timestamp();
  if v_quote.expires_at <= v_server_time then
    return jsonb_build_object('contract_version',1,'status','QUOTE_EXPIRED',
      'reason_code','QUOTE_EXPIRED','reason','Quote expired. Refresh it.',
      'retryable',false,'correlation_id',v_quote.id,'server_time',clock_timestamp(),
      'store_id',v_quote.store_id,'address_id',v_quote.address_id,'currency','INR','payable_total_paise',null);
  end if;
  return v_quote.quote_payload || jsonb_build_object('server_time',v_server_time,
    'created_at',v_quote.created_at,'expires_at',v_quote.expires_at,'lifecycle','CURRENT');
end $$;

-- Explicitly revoke default PUBLIC/anon execution on private entry functions,
-- then grant execute only to authenticated role for invoker delegation.
revoke all on all functions in schema checkout_private from public, anon, authenticated;
revoke all on function checkout_private.quote_owned(text, uuid, uuid) from public, anon, authenticated;
revoke all on function checkout_private.status_owned(uuid) from public, anon, authenticated;
grant execute on function checkout_private.quote_owned(text, uuid, uuid) to authenticated;
grant execute on function checkout_private.status_owned(uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 12. Public API Wrappers (SECURITY INVOKER)
-- ----------------------------------------------------------------------------

create function public.checkout_quote(
  p_store_id text,
  p_address_id uuid,
  p_request_id uuid
) returns jsonb
language plpgsql security invoker set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in to request a checkout quote' using errcode = '42501';
  end if;
  if p_request_id is null then
    raise exception 'A client request UUID is required' using errcode = '22023';
  end if;
  return checkout_private.quote_owned(p_store_id, p_address_id, p_request_id);
end $$;

create function public.checkout_quote_status(p_quote_id uuid) returns jsonb
language plpgsql security invoker set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in to inspect a checkout quote' using errcode = '42501';
  end if;
  return checkout_private.status_owned(p_quote_id);
end $$;

revoke all on function public.checkout_quote(text, uuid, uuid) from public, anon, authenticated;
revoke all on function public.checkout_quote_status(uuid) from public, anon, authenticated;
grant execute on function public.checkout_quote(text, uuid, uuid) to authenticated;
grant execute on function public.checkout_quote_status(uuid) to authenticated;
