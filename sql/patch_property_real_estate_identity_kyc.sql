-- Property & Real Estate is Tier C. Require approved identity KYC for
-- provider capability declarations before the provider identity chooser.
-- This category rule also supports the existing verification requirements
-- RPC and client fallback evaluator.

begin;

update public.verification_requirements
set identity_required = true,
    phone_required = false,
    provider_verification_required = false,
    evidence_requirements = '[]'::jsonb,
    is_active = true,
    updated_at = now()
where scope_type = 'category'
  and scope_id = 'property_real_estate';

-- Avoid assuming a particular unique index. Newer installations include
-- provider_type in the unique index; older ones use (scope_type, scope_id).
insert into public.verification_requirements
  (scope_type, scope_id, identity_required, phone_required,
   provider_verification_required, evidence_requirements, is_active)
select 'category', 'property_real_estate', true, false, false, '[]'::jsonb, true
where not exists (
  select 1
  from public.verification_requirements
  where scope_type = 'category'
    and scope_id = 'property_real_estate'
);

commit;
