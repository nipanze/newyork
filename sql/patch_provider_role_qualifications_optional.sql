-- Provider role qualifications are optional profile details. They may be
-- submitted as evidence for review, but they must not block saving a role or
-- declaring a work capability. Category identity KYC rules remain in force.

begin;

update public.role_qualifications
set is_required_proof = false
where is_required_proof = true;

update public.need_capabilities
set verification_policy = 'optional_proof'
where capability_type = 'work'
  and verification_policy = 'required_proof';

update public.verification_requirements r
set provider_verification_required = false,
    updated_at = now()
where r.scope_type = 'capability'
  and r.scope_id in (
    select nc.slug
    from public.need_capabilities nc
    where nc.capability_type = 'work'
  );

commit;
