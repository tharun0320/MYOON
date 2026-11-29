-- LOCAL ONLY synthetic data (Step 03B): three sellers who finished account creation (02B) and can
-- start business onboarding. Phone-only Auth users with a verified synthetic business email.
--   +91 90000 00109, …110, …111 — test codes in ../config.toml [auth.sms.test_otp].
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
  ('0b000000-0000-4000-8000-000000000109'::uuid, '919000000109', 'Local onboarding seller 109'),
  ('0b000000-0000-4000-8000-000000000110'::uuid, '919000000110', 'Local onboarding seller 110'),
  ('0b000000-0000-4000-8000-000000000111'::uuid, '919000000111', 'Local onboarding seller 111')
) as u(id, phone, label)
where not exists (select 1 from auth.users x where x.id = u.id);

insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select u.id::text, u.id, jsonb_build_object('sub', u.id::text, 'phone', u.phone, 'phone_verified', true), 'phone', now(), now(), now()
from auth.users u
where u.id::text in ('0b000000-0000-4000-8000-000000000109', '0b000000-0000-4000-8000-000000000110', '0b000000-0000-4000-8000-000000000111')
  and not exists (select 1 from auth.identities i where i.user_id = u.id);

insert into public.seller_accounts (user_id, status, business_email, business_email_verified_at, registered_at)
select u.id, 'registered', 'seller.' || right(u.phone, 3) || '@boutique.example', now(), now()
from auth.users u
where u.id::text in ('0b000000-0000-4000-8000-000000000109', '0b000000-0000-4000-8000-000000000110', '0b000000-0000-4000-8000-000000000111')
on conflict (user_id) do nothing;
