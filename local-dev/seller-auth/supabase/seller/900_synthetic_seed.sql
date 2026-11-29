-- LOCAL ONLY synthetic data (Step 01B). Fake people, fake stores, fake +91 90000 001xx numbers.
-- The matching fixed OTP codes live only in ../config.toml [auth.sms.test_otp].
--
--   ...101 owner   of local-test-store-a      ...103 staff   of local-test-store-a
--   ...102 manager of local-test-store-a      ...104 customer (no store)
--   ...105 has NO auth user: proves returning sign-in never creates one.
--   local-test-store-b belongs to nobody above: proves cross-store isolation.
--
-- Step 03D: every insert is guarded, so a clean build works (010 already created ...108 and its
-- identity before this file runs) and re-running this file changes nothing.

insert into auth.users (
  instance_id, id, aud, role, phone, phone_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at, is_sso_user, is_anonymous,
  confirmation_token, recovery_token, email_change_token_new, email_change, phone_change,
  phone_change_token, email_change_token_current, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.phone, now(),
  '{"provider":"phone","providers":["phone"]}'::jsonb, jsonb_build_object('display_name', u.label),
  now(), now(), false, false, '', '', '', '', '', '', '', ''
from (values
  ('0b000000-0000-4000-8000-000000000101'::uuid, '919000000101', 'Local test owner'),
  ('0b000000-0000-4000-8000-000000000102'::uuid, '919000000102', 'Local test manager'),
  ('0b000000-0000-4000-8000-000000000103'::uuid, '919000000103', 'Local test staff'),
  ('0b000000-0000-4000-8000-000000000104'::uuid, '919000000104', 'Local test customer')
) as u(id, phone, label)
where not exists (select 1 from auth.users x where x.id = u.id);

-- Only the four users above, and only if they have no phone identity yet.
insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select u.id::text, u.id, jsonb_build_object('sub', u.id::text, 'phone', u.phone, 'phone_verified', true),
  'phone', now(), now(), now()
from auth.users u
where u.id in ('0b000000-0000-4000-8000-000000000101', '0b000000-0000-4000-8000-000000000102',
               '0b000000-0000-4000-8000-000000000103', '0b000000-0000-4000-8000-000000000104')
  and not exists (select 1 from auth.identities i where i.user_id = u.id and i.provider = 'phone');

insert into public.stores (id, name, status, is_demo) values
  ('local-test-store-a', 'Local Test Boutique A', 'approved', true),
  ('local-test-store-b', 'Local Test Boutique B', 'approved', true)
on conflict (id) do nothing;

insert into public.store_staff (user_id, store_id, role) values
  ('0b000000-0000-4000-8000-000000000101', 'local-test-store-a', 'owner'),
  ('0b000000-0000-4000-8000-000000000102', 'local-test-store-a', 'manager'),
  ('0b000000-0000-4000-8000-000000000103', 'local-test-store-a', 'staff')
on conflict (user_id, store_id) do nothing;
