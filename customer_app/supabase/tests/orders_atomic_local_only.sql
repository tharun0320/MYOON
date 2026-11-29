\set ON_ERROR_STOP on
begin;
create function pg_temp.check(ok boolean,label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(sql text,code text) returns boolean language plpgsql as $$
begin execute sql;return false;exception when others then return sqlstate=code;end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
do $$ declare q jsonb;r jsonb;r2 jsonb;req uuid:=gen_random_uuid();qid uuid;begin
 q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
 perform pg_temp.check(q->>'status'='READY','real 010 evaluator issues READY');
 qid:=(q->>'quote_id')::uuid;
 r:=public.order_create_cod(qid,req);
 perform pg_temp.check(r->>'status'='ORDER_CREATED','READY creates order');
 perform pg_temp.check((select count(*) from public.orders)=1,'one header');
 perform pg_temp.check((select count(*) from public.order_items)=1,'one immutable item');
 perform pg_temp.check((select count(*) from public.order_payments where payment_status='pending_collection')=1,'one pending COD record');
 perform pg_temp.check((select amount_paise=(q->'pricing'->>'total_payable_paise')::bigint and collected_at is null and collected_by_partner_id is null from public.order_payments),'COD amount exact and no collection');
 perform pg_temp.check((select count(*) from public.order_status_events where to_status='placed')=1,'initial placed event only');
 perform pg_temp.check((select total_payable_paise from public.orders)=(q->'pricing'->>'total_payable_paise')::bigint,'payable exact');
 perform pg_temp.check((select tax_paise from public.orders)=(q->'pricing'->>'total_tax_informational_paise')::bigint,'GST informational exact');
 perform pg_temp.check((select cgst_paise+sgst_paise+igst_paise from public.orders)=(select tax_paise from public.orders),'GST split exact');
 r2:=public.order_create_cod(qid,req);
 perform pg_temp.check(r2=r,'network retry returns exact original result');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_cod(%L,%L)',gen_random_uuid(),req),'22023'),'request mismatch rejected');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_cod(%L,%L)',qid,gen_random_uuid()),'22023'),'different request cannot consume quote twice');
 execute 'reset role';
 perform pg_temp.check((select stock_quantity from public.product_offers where id='gate-c-010-offer')=9,'stock deducted once');
 perform pg_temp.check((select count(*) from public.delivery_assignments)=0,'no delivery assignment created');
 perform pg_temp.check((select count(*) from public.customer_carts)=0,'ordered boutique cart removed');
 perform pg_temp.check((select reason_code='ORDER_CREATED' and superseded_at is not null from public.checkout_quotes where id=qid),'consumed quote recorded');
 perform pg_temp.check((select count(*) from public.checkout_quotes)=1,'dry re-evaluation leaves no extra quotes');
 perform pg_temp.check((select quote_snapshot->'quote_payload'->'pricing' from orders_private.creation_receipts)=q->'pricing','complete fiscal snapshot retained');
 update public.checkout_quotes set expires_at=clock_timestamp()-interval '1 day' where id=qid;
 execute 'set local role authenticated';
 perform pg_temp.check(public.order_create_cod(qid,req)=r,'retry after expiry still returns committed order');
 perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad78',true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_cod(%L,%L)',qid,req),'42501'),'foreign customer rejected');
 perform set_config('request.jwt.claim.sub','',true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_cod(%L,%L)',qid,req),'42501'),'missing identity rejected');
end $$;
reset role;
rollback;

begin;
create function pg_temp.check(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(sql text,code text) returns boolean language plpgsql as $$begin execute sql;return false;exception when others then return sqlstate=code;end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
do $$ declare qid uuid;kind text;begin
 for kind in select unnest(array['expired','invalidated','nonready','nullstock','nostock','price','address','cart','config','cod','rowtamper','linetamper','rollback']) loop
  begin
   qid:=(public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid())->>'quote_id')::uuid;
   execute 'reset role';
   case kind
   when 'expired' then update public.checkout_quotes set expires_at=clock_timestamp()-interval '1 second' where id=qid;
   when 'invalidated' then update public.checkout_quotes set superseded_at=clock_timestamp() where id=qid;
   when 'nonready' then update public.checkout_quotes set status='DELIVERY_UNAVAILABLE' where id=qid;
   when 'nullstock' then update public.product_offers set stock_quantity=null where id='gate-c-010-offer';
   when 'nostock' then update public.product_offers set stock_quantity=0,in_stock=false where id='gate-c-010-offer';
   when 'price' then update public.product_offers set price_paise=150001 where id='gate-c-010-offer';
   when 'address' then update public.customer_addresses set line2='SYNTHETIC edit' where id='c0100000-0000-4000-8000-000000000008';
   when 'cart' then update public.cart_lines set observed_price_paise=150001 where user_id='00000000-0000-0000-0000-00000000ad77';
   when 'rowtamper' then update public.checkout_quotes set total_payable_paise=1 where id=qid;
   when 'linetamper' then update public.checkout_quote_lines set quantity=2 where quote_id=qid;
   when 'config' then update public.store_delivery_policies set status='SUSPENDED' where store_id='gate-c-010-store';
   when 'cod' then update orders_private.cod_permissions set enabled=false;
   when 'rollback' then null;
   end case;
   if kind='rollback' then
     execute 'create function pg_temp.inject_failure() returns trigger language plpgsql as $f$begin raise exception ''injected failure'' using errcode=''PZ099'';end$f$';
     execute 'create trigger inject_failure before insert on public.order_payments for each row execute function pg_temp.inject_failure()';
   end if;
   execute 'set local role authenticated';
   perform pg_temp.check(pg_temp.rejects(format('select public.order_create_cod(%L,%L)',qid,gen_random_uuid()),case when kind='rollback' then 'PZ099' else '22023' end),'reject '||kind);
   execute 'reset role';
   perform pg_temp.check((select count(*) from public.orders)=0 and (select count(*) from public.order_items)=0 and (select count(*) from public.order_payments)=0 and (select count(*) from public.order_status_events)=0 and (select count(*) from orders_private.creation_receipts)=0,'no partial writes '||kind);
   if kind='rollback' then
     perform pg_temp.check((select stock_quantity from public.product_offers where id='gate-c-010-offer')=10,'failure restores inventory');
     perform pg_temp.check((select count(*) from public.cart_lines)=1,'failure restores cart');
     perform pg_temp.check((select superseded_at is null from public.checkout_quotes where id=qid),'failure restores quote');
   end if;
   raise exception 'reset case' using errcode='PZ001';
  exception when sqlstate 'PZ001' then null;
  end;
 end loop;
 execute 'set local role anon';
 perform pg_temp.check(pg_temp.rejects('select public.order_create_cod(gen_random_uuid(),gen_random_uuid())','42501'),'anonymous RPC denied');
end $$;
reset role;
select pg_temp.check(not has_table_privilege('authenticated','orders_private.creation_receipts','SELECT'),'private snapshots not readable');
select pg_temp.check(not has_table_privilege('authenticated','public.orders','INSERT'),'direct header writes denied');
select pg_temp.check(not has_function_privilege('anon','orders_private.create_cod_order(uuid,uuid)','EXECUTE'),'private creation not anonymous');
rollback;
