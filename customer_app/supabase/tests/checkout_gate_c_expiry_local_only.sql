-- Execute only after wall-clock expiry in the approved new isolated container.
\set ON_ERROR_STOP on
\o /dev/null
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
do $$
declare qid uuid;r jsonb;
begin
  select id into strict qid from public.checkout_quotes
  where user_id='00000000-0000-0000-0000-00000000ad77'
    and request_id='c0100000-0000-4000-8000-000000000011'
    and expires_at <= clock_timestamp();
  r:=public.checkout_quote_status(qid);
  if r->>'status' is distinct from 'QUOTE_EXPIRED'
     or r->>'payable_total_paise' is not null or r ? 'pricing' then
    raise exception 'FAIL: actual wall-clock expiry must suppress stale pricing';
  end if;
  raise notice 'PASS: actual 60-second wall-clock expiry rejects stale pricing without timestamp rewriting';
end $$;
commit;
