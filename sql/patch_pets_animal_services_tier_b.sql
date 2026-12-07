-- Pets & Animal Services is Tier B for ordinary care. Require phone
-- verification for category entry, and identity KYC for higher-risk
-- capability declarations. Existing role evidence policies continue to
-- require veterinary registration and review relevant animal credentials.

begin;

update public.verification_requirements
set identity_required = false,
    phone_required = true,
    provider_verification_required = false,
    evidence_requirements = '[]'::jsonb,
    is_active = true,
    updated_at = now()
where scope_type = 'category'
  and scope_id = 'pets_animal_services';

insert into public.verification_requirements
  (scope_type, scope_id, identity_required, phone_required,
   provider_verification_required, evidence_requirements, is_active)
select 'category', 'pets_animal_services', false, true, false, '[]'::jsonb, true
where not exists (
  select 1 from public.verification_requirements
  where scope_type = 'category'
    and scope_id = 'pets_animal_services'
);

-- Capability-specific identity checks for clinical and higher-risk animal
-- services. Credential evidence remains a separate provider review.
update public.verification_requirements
set identity_required = true,
    phone_required = false,
    provider_verification_required = false,
    is_active = true,
    updated_at = now()
where scope_type = 'capability'
  and scope_id in (
    'animal_veterinary_care',
    'animal_herd_health',
    'animal_transport',
    'animal_breeding',
    'work_veterinarian',
    'work_veterinary_livestock_officer'
  );

insert into public.verification_requirements
  (scope_type, scope_id, identity_required, phone_required,
   provider_verification_required, evidence_requirements, is_active)
select 'capability', capability_slug, true, false, false, '[]'::jsonb, true
from unnest(array[
  'animal_veterinary_care',
  'animal_herd_health',
  'animal_transport',
  'animal_breeding',
  'work_veterinarian',
  'work_veterinary_livestock_officer'
]) as capabilities(capability_slug)
where not exists (
  select 1 from public.verification_requirements r
  where r.scope_type = 'capability'
    and r.scope_id = capability_slug
);

-- Replace the legacy blanket provider KYC trigger with the existing
-- hierarchical rule evaluator, keeping the server as the source of truth.
create or replace function private.trg_enforce_provider_capability_identity()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_category_slug text;
  v_check jsonb;
begin
  select category_slug into v_category_slug
  from public.need_capabilities
  where slug = new.capability_slug;

  if v_category_slug is null then
    raise exception 'Provider capability category was not found.'
      using errcode = 'P0215';
  end if;

  v_check := private.check_verification_requirement(
    new.user_id,
    'declare_provider_capability',
    v_category_slug,
    new.capability_slug
  );

  if not coalesce((v_check->>'allowed')::boolean, false) then
    raise exception 'Cannot declare provider capability: %',
      coalesce(v_check->>'reason', 'verification_required')
      using errcode = 'P0213';
  end if;

  return new;
end;
$$;

commit;
