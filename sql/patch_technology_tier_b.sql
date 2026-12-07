-- Move Technology & Digital to Tier B. Keep its existing role evidence
-- policies, but require phone verification and approved identity KYC.
-- Technology is no longer subject to Tier A company-document requirements.

begin;

update public.verification_requirements
set identity_required = true,
    phone_required = true,
    is_active = true,
    updated_at = now()
where scope_type = 'category'
  and scope_id = 'technology_digital';

insert into public.verification_requirements
  (scope_type, scope_id, identity_required, phone_required,
   provider_verification_required, evidence_requirements, is_active)
select 'category', 'technology_digital', true, true, false, '[]'::jsonb, true
where not exists (
  select 1 from public.verification_requirements
  where scope_type = 'category'
    and scope_id = 'technology_digital'
);

-- Capability rules outrank category rules, so upgrade existing technology
-- capability overrides too.
update public.verification_requirements r
set identity_required = true,
    phone_required = true,
    is_active = true,
    updated_at = now()
where r.scope_type = 'capability'
  and r.scope_id in (
    select nc.slug
    from public.need_capabilities nc
    where nc.category_slug = 'technology_digital'
  );

-- Technology companies are Tier B and must not be caught by the Tier A-only
-- business-registration and licence trigger.
create or replace function private.trg_require_tier_a_company_documents()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_category_slug text;
  v_provider_type text;
begin
  select nc.category_slug into v_category_slug
  from public.need_capabilities nc
  where nc.slug = new.capability_slug;

  v_provider_type := new.identity_type;
  if v_provider_type is null then
    select pcp.provider_type into v_provider_type
    from public.provider_category_profiles pcp
    where pcp.user_id = new.user_id
      and pcp.category_slug = v_category_slug;
  end if;

  if v_provider_type is distinct from 'company' then
    return new;
  end if;

  if v_category_slug in (
    'marketing_promotion',
    'photo_video_music_talent',
    'photo_video_talent',
    'music_video',
    'beauty_fashion_styling',
    'beauty_fashion',
    'events_production',
    'events_celebrations',
    'weddings_celebrations',
    'domestic_household',
    'traditional_cultural',
    'education_training'
  ) then
    if not exists (
      select 1
      from public.provider_company_verification_submissions s
      where s.user_id = new.user_id
        and s.category_slug = v_category_slug
        and s.document_type = 'business_registration'
        and s.status in ('pending', 'approved')
        and s.file_path is not null
    ) or not exists (
      select 1
      from public.provider_company_verification_submissions s
      where s.user_id = new.user_id
        and s.category_slug = v_category_slug
        and s.document_type = 'business_licence'
        and s.status in ('pending', 'approved')
        and s.file_path is not null
    ) then
      raise exception 'Tier A Company providers must submit a business registration certificate and business licence.'
        using errcode = 'P0213';
    end if;
  end if;

  return new;
end;
$$;

commit;
