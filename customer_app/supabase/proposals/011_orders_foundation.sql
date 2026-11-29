-- ============================================================================
-- MYOON Orders Stage 3: Orders Database Foundation (Proposal 011)
-- 
-- Architecture Conformance:
-- - Strict Home Delivery only.
-- - One order per boutique.
-- - Cash on Delivery (COD) first.
-- - Separate order lifecycle, delivery assignment, and COD payment states.
-- - Immutable historical prices, taxes, address snapshots, and item details.
-- - Numeric stock tracking for all orderable products (including variantless).
-- - Append-only audit history with tamper prevention.
-- - Strict RLS: Owner isolation, store staff scoping, delivery partner authorization.
-- - Database-enforced uniqueness of active delivery assignments.
-- - Secure delivery partner contact visibility and immediate revocation.
-- - Cancellation request review workflow for Packing with escalation support.
-- - COD collection evidence and administrative reconciliation support.
-- ============================================================================

create schema if not exists orders_private;
revoke all on schema orders_private from public, anon, authenticated;
grant usage on schema orders_private to authenticated;

-- ----------------------------------------------------------------------------
-- 1. Variantless Product Stock Support
-- ----------------------------------------------------------------------------
-- Ensure product_offers supports numeric stock tracking for products without variants.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'product_offers'
      and column_name = 'stock_quantity'
  ) then
    alter table public.product_offers
      add column stock_quantity integer check (stock_quantity is null or stock_quantity >= 0);
  end if;
end $$;

-- ----------------------------------------------------------------------------
-- 2. Staff, Seller & Role Authorization Tables
-- ----------------------------------------------------------------------------

-- Store Staff (Sellers & Managers)
create table if not exists public.store_staff (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  store_id text not null references public.stores(id) on delete cascade,
  role text not null check (role in ('owner', 'manager', 'staff')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, store_id)
);
create index if not exists store_staff_user_idx on public.store_staff(user_id) where is_active;
create index if not exists store_staff_store_idx on public.store_staff(store_id) where is_active;

-- Delivery Partners (Riders)
create table if not exists public.delivery_partners (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  full_name text not null check (char_length(btrim(full_name)) between 1 and 100 and full_name !~ '[[:cntrl:]]'),
  phone_number text not null check (phone_number ~ '^\+[1-9][0-9]{7,14}$' or phone_number ~ '^[6-9][0-9]{9}$'),
  vehicle_type text check (vehicle_type is null or vehicle_type in ('motorcycle', 'scooter', 'bicycle', 'electric_vehicle', 'other')),
  is_active boolean not null default true,
  is_verified boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists delivery_partners_active_idx on public.delivery_partners(user_id) where is_active and is_verified;

-- Platform Admin Users (Audited Oversight)
create table if not exists public.admin_users (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  role text not null default 'support_admin' check (role in ('super_admin', 'support_admin')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 3. Core Orders Table
-- ----------------------------------------------------------------------------
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_reference text not null unique check (order_reference ~ '^MY-[0-9]{8}-[0-9A-Z]{4,8}$'),
  user_id uuid not null references auth.users(id),
  store_id text not null references public.stores(id),
  quote_id uuid not null unique references public.checkout_quotes(id),
  request_id uuid not null,
  order_status text not null default 'placed' check (
    order_status in ('placed', 'confirmed', 'packing', 'ready_for_delivery', 'out_for_delivery', 'delivered', 'cancelled')
  ),
  fulfillment_method text not null default 'home_delivery' check (fulfillment_method = 'home_delivery'),
  
  -- Immutable Boutique Snapshot
  store_name text not null check (char_length(btrim(store_name)) between 1 and 120),
  store_address text not null check (char_length(btrim(store_address)) <= 240),
  
  -- Immutable Delivery Address Snapshot
  recipient_name text not null check (char_length(btrim(recipient_name)) between 1 and 100 and recipient_name !~ '[[:cntrl:]]'),
  contact_mobile text not null check (contact_mobile ~ '^[6-9][0-9]{9}$'),
  address_line1 text not null check (char_length(btrim(address_line1)) between 1 and 200 and address_line1 !~ '[[:cntrl:]]'),
  address_line2 text check (address_line2 is null or (char_length(btrim(address_line2)) <= 200 and address_line2 !~ '[[:cntrl:]]')),
  city text not null check (char_length(btrim(city)) between 1 and 100 and city !~ '[[:cntrl:]]'),
  state text not null check (char_length(btrim(state)) between 1 and 100 and state !~ '[[:cntrl:]]'),
  postal_code text not null check (postal_code ~ '^[1-9][0-9]{5}$'),

  -- Financial Totals (Paise Integers)
  currency text not null default 'INR' check (currency = 'INR'),
  subtotal_paise bigint not null check (subtotal_paise >= 0),
  delivery_fee_paise bigint not null default 0 check (delivery_fee_paise >= 0),
  tax_paise bigint not null default 0 check (tax_paise >= 0),
  cgst_paise bigint not null default 0 check (cgst_paise >= 0),
  sgst_paise bigint not null default 0 check (sgst_paise >= 0),
  igst_paise bigint not null default 0 check (igst_paise >= 0),
  is_interstate boolean not null,
  total_payable_paise bigint not null check (total_payable_paise > 0),

  -- Stock Allocation & Cancellation State
  stock_allocated boolean not null default true,
  stock_restored boolean not null default false,
  cancellation_reason text check (cancellation_reason is null or char_length(btrim(cancellation_reason)) between 1 and 500),
  cancellation_actor text check (cancellation_actor is null or cancellation_actor in ('customer', 'seller', 'system', 'admin')),
  cancelled_at timestamptz,

  -- Timestamps
  placed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  unique (user_id, request_id)
);

create index if not exists orders_user_placed_idx on public.orders(user_id, placed_at desc);
create index if not exists orders_store_status_idx on public.orders(store_id, order_status, placed_at desc);
create index if not exists orders_reference_idx on public.orders(order_reference);

-- ----------------------------------------------------------------------------
-- 4. Order Items (Immutable Line Snapshots)
-- ----------------------------------------------------------------------------
create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id text not null references public.products(id),
  variant_id text,
  offer_id text not null,

  -- Item Snapshots
  product_name text not null check (char_length(btrim(product_name)) between 1 and 160),
  variant_size text check (variant_size is null or char_length(btrim(variant_size)) <= 40),
  variant_color text check (variant_color is null or char_length(btrim(variant_color)) <= 60),
  image_url text check (image_url is null or char_length(image_url) <= 1000),
  hsn_code text not null check (hsn_code ~ '^[0-9]{4,8}$'),

  -- Financials
  quantity integer not null check (quantity between 1 and 10),
  unit_price_paise bigint not null check (unit_price_paise > 0),
  line_total_paise bigint not null check (line_total_paise > 0),
  tax_paise bigint not null default 0 check (tax_paise >= 0),
  cgst_paise bigint not null default 0 check (cgst_paise >= 0),
  sgst_paise bigint not null default 0 check (sgst_paise >= 0),
  igst_paise bigint not null default 0 check (igst_paise >= 0),

  created_at timestamptz not null default now()
);
create index if not exists order_items_order_idx on public.order_items(order_id);

-- ----------------------------------------------------------------------------
-- 5. Order Status Events (Append-Only Audit Log)
-- ----------------------------------------------------------------------------
create table if not exists public.order_status_events (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  from_status text check (from_status is null or from_status in ('placed', 'confirmed', 'packing', 'ready_for_delivery', 'out_for_delivery', 'delivered', 'cancelled')),
  to_status text not null check (to_status in ('placed', 'confirmed', 'packing', 'ready_for_delivery', 'out_for_delivery', 'delivered', 'cancelled', 'cancellation_requested')),
  actor_type text not null check (actor_type in ('customer', 'seller', 'delivery_partner', 'system', 'admin')),
  actor_id uuid references auth.users(id),
  notes text check (notes is null or char_length(notes) <= 500),
  created_at timestamptz not null default now()
);
create index if not exists order_status_events_order_idx on public.order_status_events(order_id, created_at asc);

-- ----------------------------------------------------------------------------
-- 6. Order Payments (Independent COD Payment Ledger)
-- ----------------------------------------------------------------------------
create table if not exists public.order_payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  payment_method text not null default 'cash_on_delivery' check (payment_method = 'cash_on_delivery'),
  payment_status text not null default 'pending_collection' check (
    payment_status in ('pending_collection', 'collected', 'voided', 'reconciled')
  ),
  amount_paise bigint not null check (amount_paise > 0),

  -- Collection Evidence
  collected_at timestamptz,
  collected_by_partner_id uuid references auth.users(id),
  collection_notes text check (collection_notes is null or char_length(collection_notes) <= 500),

  -- Administrative Reconciliation
  reconciled_at timestamptz,
  reconciled_by uuid references auth.users(id),
  reconciliation_reference text check (reconciliation_reference is null or char_length(btrim(reconciliation_reference)) <= 120),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 7. Order Cancellation Requests (Packing Review Workflow)
-- ----------------------------------------------------------------------------
create table if not exists public.order_cancellation_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  reason text not null check (char_length(btrim(reason)) between 3 and 500),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'escalated')),
  review_notes text check (review_notes is null or char_length(review_notes) <= 500),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists order_cancellation_active_req_idx
  on public.order_cancellation_requests(order_id)
  where status in ('pending', 'escalated');

-- ----------------------------------------------------------------------------
-- 8. Delivery Assignments (Broadcast, Atomic Claim & Tracking)
-- ----------------------------------------------------------------------------
create table if not exists public.delivery_assignments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  partner_id uuid references auth.users(id),
  status text not null default 'broadcast' check (
    status in ('broadcast', 'assigned', 'declined', 'completed', 'revoked')
  ),
  broadcast_at timestamptz not null default now(),
  assigned_at timestamptz,
  completed_at timestamptz,
  revoked_at timestamptz,
  revocation_reason text check (revocation_reason is null or char_length(revocation_reason) <= 500),
  created_at timestamptz not null default now()
);

-- Database-enforced uniqueness: At most ONE active (broadcast or assigned) assignment per order!
create unique index if not exists delivery_assignments_one_active_idx
  on public.delivery_assignments(order_id)
  where status in ('broadcast', 'assigned');

create index if not exists delivery_assignments_partner_idx
  on public.delivery_assignments(partner_id, status)
  where partner_id is not null;

-- ----------------------------------------------------------------------------
-- 9. Tamper Prevention Triggers & Immutability Guarantees
-- ----------------------------------------------------------------------------

-- Prevent modification of append-only audit events
create or replace function orders_private.prevent_audit_tampering()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'Order status events are append-only audit records' using errcode = '42501';
end;
$$;

drop trigger if exists order_status_events_no_update on public.order_status_events;
create trigger order_status_events_no_update
  before update or delete on public.order_status_events
  for each row execute function orders_private.prevent_audit_tampering();

-- Prevent deletion of orders and tampering of immutable financial/address snapshots
create or replace function orders_private.prevent_order_tampering()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'Orders cannot be deleted' using errcode = '42501';
  end if;

  if tg_op = 'UPDATE' then
    if new.id is distinct from old.id or
       new.order_reference is distinct from old.order_reference or
       new.user_id is distinct from old.user_id or
       new.store_id is distinct from old.store_id or
       new.quote_id is distinct from old.quote_id or
       new.request_id is distinct from old.request_id or
       new.fulfillment_method is distinct from old.fulfillment_method or
       new.store_name is distinct from old.store_name or
       new.store_address is distinct from old.store_address or
       new.recipient_name is distinct from old.recipient_name or
       new.contact_mobile is distinct from old.contact_mobile or
       new.address_line1 is distinct from old.address_line1 or
       new.address_line2 is distinct from old.address_line2 or
       new.city is distinct from old.city or
       new.state is distinct from old.state or
       new.postal_code is distinct from old.postal_code or
       new.currency is distinct from old.currency or
       new.subtotal_paise is distinct from old.subtotal_paise or
       new.delivery_fee_paise is distinct from old.delivery_fee_paise or
       new.tax_paise is distinct from old.tax_paise or
       new.cgst_paise is distinct from old.cgst_paise or
       new.sgst_paise is distinct from old.sgst_paise or
       new.igst_paise is distinct from old.igst_paise or
       new.is_interstate is distinct from old.is_interstate or
       new.total_payable_paise is distinct from old.total_payable_paise or
       new.placed_at is distinct from old.placed_at or
       new.created_at is distinct from old.created_at then
      raise exception 'Order identity, address, and financial snapshots are immutable' using errcode = '42501';
    end if;

    new.updated_at := clock_timestamp();
  end if;

  return new;
end;
$$;

drop trigger if exists orders_no_tampering on public.orders;
create trigger orders_no_tampering
  before update or delete on public.orders
  for each row execute function orders_private.prevent_order_tampering();

-- Prevent modification or deletion of order items
create or replace function orders_private.prevent_item_tampering()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'Order items are immutable snapshots' using errcode = '42501';
end;
$$;

drop trigger if exists order_items_no_tampering on public.order_items;
create trigger order_items_no_tampering
  before update or delete on public.order_items
  for each row execute function orders_private.prevent_item_tampering();

-- ----------------------------------------------------------------------------
-- 10. Row Level Security & Least-Privilege Permissions
-- ----------------------------------------------------------------------------
alter table public.store_staff enable row level security;
alter table public.delivery_partners enable row level security;
alter table public.admin_users enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_status_events enable row level security;
alter table public.order_payments enable row level security;
alter table public.order_cancellation_requests enable row level security;
alter table public.delivery_assignments enable row level security;

-- Revoke all direct client DML
revoke all on public.store_staff, public.delivery_partners, public.admin_users,
  public.orders, public.order_items, public.order_status_events,
  public.order_payments, public.order_cancellation_requests, public.delivery_assignments
  from public, anon, authenticated;

-- Grant selective SELECT to authenticated
grant select on public.store_staff, public.delivery_partners,
  public.orders, public.order_items, public.order_status_events,
  public.order_payments, public.order_cancellation_requests, public.delivery_assignments
  to authenticated;

-- (admin_users has NO client grant; evaluated exclusively via security definers)

-- Helper functions for authorization checks
create or replace function orders_private.is_store_staff(p_store_id text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.store_staff
    where user_id = auth.uid()
      and store_id = p_store_id
      and is_active = true
  );
$$;

create or replace function orders_private.is_delivery_partner()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.delivery_partners
    where user_id = auth.uid()
      and is_active = true
      and is_verified = true
  );
$$;

create or replace function orders_private.is_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.admin_users
    where user_id = auth.uid()
      and is_active = true
  );
$$;

create or replace function orders_private.is_delivery_partner_assigned(p_order_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.delivery_assignments
    where order_id = p_order_id
      and partner_id = auth.uid()
      and status = 'assigned'
  );
$$;

create or replace function orders_private.can_customer_view_assignment(p_order_id uuid, p_assignment_status text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.orders
    where id = p_order_id
      and user_id = auth.uid()
      and p_assignment_status = 'assigned'
      and order_status in ('ready_for_delivery', 'out_for_delivery')
  );
$$;

create or replace function orders_private.can_seller_view_assignment(p_order_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.orders o
    join public.store_staff ss on ss.store_id = o.store_id
    where o.id = p_order_id
      and ss.user_id = auth.uid()
      and ss.is_active = true
  );
$$;

create or replace function orders_private.can_customer_view_partner(p_partner_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.delivery_assignments da
    join public.orders o on o.id = da.order_id
    where da.partner_id = p_partner_id
      and da.status = 'assigned'
      and o.user_id = auth.uid()
      and o.order_status in ('ready_for_delivery', 'out_for_delivery')
  );
$$;

-- RLS Policies: store_staff
create policy store_staff_read_own on public.store_staff for select
  to authenticated using (user_id = auth.uid() or orders_private.is_admin());

-- RLS Policies: delivery_partners
-- Partner reads own profile; Customer reads partner details ONLY when actively assigned to their order!
create policy delivery_partners_read on public.delivery_partners for select
  to authenticated using (
    user_id = auth.uid()
    or orders_private.is_admin()
    or orders_private.can_customer_view_partner(user_id)
  );

-- RLS Policies: orders
create policy orders_read on public.orders for select
  to authenticated using (
    user_id = auth.uid()
    or orders_private.is_store_staff(store_id)
    or orders_private.is_admin()
    or orders_private.is_delivery_partner_assigned(id)
  );

-- RLS Policies: order_items
create policy order_items_read on public.order_items for select
  to authenticated using (
    exists (
      select 1 from public.orders o
      where o.id = order_items.order_id
        and (
          o.user_id = auth.uid()
          or orders_private.is_store_staff(o.store_id)
          or orders_private.is_admin()
          or orders_private.is_delivery_partner_assigned(o.id)
        )
    )
  );

-- RLS Policies: order_status_events
create policy order_status_events_read on public.order_status_events for select
  to authenticated using (
    exists (
      select 1 from public.orders o
      where o.id = order_status_events.order_id
        and (
          o.user_id = auth.uid()
          or orders_private.is_store_staff(o.store_id)
          or orders_private.is_admin()
        )
    )
  );

-- RLS Policies: order_payments
create policy order_payments_read on public.order_payments for select
  to authenticated using (
    exists (
      select 1 from public.orders o
      where o.id = order_payments.order_id
        and (
          o.user_id = auth.uid()
          or orders_private.is_store_staff(o.store_id)
          or orders_private.is_admin()
          or orders_private.is_delivery_partner_assigned(o.id)
        )
    )
  );

-- RLS Policies: order_cancellation_requests
create policy order_cancellation_requests_read on public.order_cancellation_requests for select
  to authenticated using (
    user_id = auth.uid()
    or orders_private.is_admin()
    or exists (
      select 1 from public.orders o
      where o.id = order_cancellation_requests.order_id
        and orders_private.is_store_staff(o.store_id)
    )
  );

-- RLS Policies: delivery_assignments
create policy delivery_assignments_read on public.delivery_assignments for select
  to authenticated using (
    orders_private.is_admin()
    or (
      orders_private.is_delivery_partner() and (
        (status = 'broadcast' and partner_id is null)
        or partner_id = auth.uid()
      )
    )
    or orders_private.can_seller_view_assignment(order_id)
    or orders_private.can_customer_view_assignment(order_id, status)
  );
