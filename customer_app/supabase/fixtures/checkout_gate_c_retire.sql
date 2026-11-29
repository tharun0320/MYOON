-- PREPARED ONLY. Separate retirement approval and settled-request evidence required.
-- Keep all quote/history/counter rows. Never delete a user or referenced catalog.
\set ON_ERROR_STOP on
select :'HOST' = 'db.lwjkngivfhgkliqiucwv.supabase.co' as correct_target \gset
\if :correct_target
\else
  \echo 'STOP: unexpected database endpoint.'
  \quit 3
\endif
\if :{?approved_test_owner}
\else
  \echo 'STOP: expected fixture owner required.'
  \quit 3
\endif
\if :{?requests_settled}
\else
  \echo 'STOP: independently verify requests/retries are settled before retirement.'
  \quit 3
\endif
\if :requests_settled
\else
  \quit 3
\endif
begin;
set local lock_timeout='5s';
set local statement_timeout='30s';
select set_config('myoon.gate_c.owner', :'approved_test_owner', true) as bound_owner \gset
do $guard$
begin
  if not exists(select 1 from public.stores where id='gate-c-010-store' and is_demo
      and name='SYNTHETIC CHECKOUT TEST - NOT A BUSINESS')
     or not exists(select 1 from public.customer_carts
      where id='c0100000-0000-4000-8000-000000000009'
        and user_id=current_setting('myoon.gate_c.owner')::uuid and store_id='gate-c-010-store')
     or exists(select 1 from public.product_tax_classifications
      where hsn_code='99999999' and id<>'c0100000-0000-4000-8000-000000000004') then
    raise exception 'STOP: unexpected fixture ownership or shared HSN consumer';
  end if;
end $guard$;
update public.stores set status='suspended' where id='gate-c-010-store' and is_demo;
update public.products set is_active=false,is_featured=false where id='gate-c-010-product' and is_demo;
update public.product_offers set is_active=false
where id='gate-c-010-offer' and product_id='gate-c-010-product' and store_id='gate-c-010-store';
update public.store_delivery_policies set status='SUSPENDED',is_current=false
where id='c0100000-0000-4000-8000-000000000001' and store_id='gate-c-010-store';
update public.store_serviceable_pincodes set is_active=false
where policy_id='c0100000-0000-4000-8000-000000000001' and postal_code='600018';
update public.store_tax_profiles set verification_status='suspended',is_current=false
where id='c0100000-0000-4000-8000-000000000002' and store_id='gate-c-010-store';
update public.hsn_rate_rules set verification_status='deprecated'
where id='c0100000-0000-4000-8000-000000000003' and hsn_code='99999999';
update public.product_tax_classifications set verification_status='rejected'
where id='c0100000-0000-4000-8000-000000000004' and product_id='gate-c-010-product';
-- No transient deletions here: use authorized JWT cart_mutate/address_delete separately.
\if :{?commit_retirement}
  \if :commit_retirement
    commit;
  \else
    rollback;
  \endif
\else
  rollback;
\endif
