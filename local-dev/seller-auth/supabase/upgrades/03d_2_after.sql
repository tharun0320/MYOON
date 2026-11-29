-- LOCAL ONLY, ONE-TIME (Step 03D), after seller/020 is re-applied: keep what already-submitted non-GST
-- applications relied on, so approval rules and duplicate checks have their snapshot.
insert into seller_private.application_tax_snapshots (application_id, name_as_per_pan, pan_ciphertext, pan_nonce, pan_key_version,
  pan_hmac, pan_hmac_key_version, pan_last4, enrolment_id, eligibility_declaration_version, eligibility_declared_at, captured_at)
select a.id, t.name_as_per_pan, t.pan_ciphertext, t.pan_nonce, t.pan_key_version, t.pan_hmac, t.pan_hmac_key_version, t.pan_last4,
  t.enrolment_id, t.eligibility_declaration_version, t.eligibility_declared_at, coalesce(a.submitted_at, now())
from public.seller_applications a
join seller_private.applicant_tax_identity t on t.user_id = a.applicant_user_id
where a.taxpayer_type = 'unregistered' and a.status in ('submitted', 'changes_requested', 'approved', 'rejected')
on conflict (application_id) do nothing;
