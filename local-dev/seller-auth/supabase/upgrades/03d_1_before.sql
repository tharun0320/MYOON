-- LOCAL ONLY, ONE-TIME (Step 03D): upgrades an already-running local database built before 03D.
-- Not loaded by config.toml (clean builds get the new shape straight from seller/020). Data is kept.
-- Order: 03d_1_before.sql -> seller/020_seller_applications.sql -> 03d_2_after.sql
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'seller_private' and table_name = 'applicant_tax_identity' and column_name = 'pan_last5') then
    alter table seller_private.applicant_tax_identity drop constraint if exists applicant_tax_identity_pan_last5_check;
    alter table seller_private.applicant_tax_identity rename column pan_last5 to pan_last4;
    update seller_private.applicant_tax_identity set pan_last4 = right(pan_last4, 4);
    alter table seller_private.applicant_tax_identity
      add constraint applicant_tax_identity_pan_last4_check check (pan_last4 ~ '^[0-9]{3}[A-Z]$');
  end if;
end;
$$;
alter table seller_private.applicant_tax_identity
  add column if not exists eligibility_declaration_version text check (eligibility_declaration_version ~ '^[A-Za-z0-9._-]{1,40}$'),
  add column if not exists eligibility_declared_at timestamptz;
alter table seller_private.applicant_tax_identity drop constraint if exists applicant_tax_identity_declaration_pair;
alter table seller_private.applicant_tax_identity
  add constraint applicant_tax_identity_declaration_pair check ((eligibility_declaration_version is null) = (eligibility_declared_at is null));
-- The PAN writer gained a parameter; remove the old overload so only the new one exists.
drop function if exists public.seller_tax_identity_put(uuid, integer, uuid, text, bytea, bytea, integer, bytea, integer, text, text);
