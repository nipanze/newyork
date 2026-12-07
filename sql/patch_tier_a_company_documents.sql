-- Tier A is open after phone verification and choosing an Individual or
-- Company identity. Company identities submit a business registration
-- certificate and business licence; Individual identities use their profile
-- picture. Tier A does not require identity KYC or service-specific proof.

begin;

update public.need_capabilities
set verification_policy = 'optional_proof'
where category_slug in (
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
)
  and verification_policy = 'required_proof';

update public.verification_requirements r
set identity_required = false,
    phone_required = true,
    provider_verification_required = false,
    updated_at = now()
where r.scope_type = 'capability'
  and r.scope_id in (
    select nc.slug
    from public.need_capabilities nc
    where nc.category_slug in (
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
    )
  );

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

drop trigger if exists trg_require_tier_a_company_documents
  on public.provider_capabilities;
create trigger trg_require_tier_a_company_documents
  before insert or update of identity_type, capability_slug
  on public.provider_capabilities
  for each row execute function private.trg_require_tier_a_company_documents();

revoke all on function private.trg_require_tier_a_company_documents()
  from public, anon, authenticated;

commit;
