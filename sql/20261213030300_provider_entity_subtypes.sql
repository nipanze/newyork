begin;

alter table public.provider_company_profiles
  add column if not exists entity_subtype text not null default 'company'
    check (entity_subtype in ('company', 'organization')),
  add column if not exists organization_type text
    check (organization_type is null or char_length(organization_type) <= 120),
  add column if not exists description text
    check (description is null or char_length(description) <= 2000),
  add column if not exists contact_email text
    check (contact_email is null or char_length(contact_email) <= 254),
  add column if not exists contact_phone text
    check (contact_phone is null or char_length(contact_phone) <= 30),
  add column if not exists representative_position text
    check (representative_position is null or char_length(representative_position) <= 100);

create or replace function public.save_provider_company_profile_extension(
  p_category_slug text,
  p_profile jsonb
) returns void
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_subtype text := coalesce(p_profile->>'entity_subtype', 'company');
begin
  if v_user is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;
  if p_category_slug is null or btrim(p_category_slug) = ''
     or p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'Provider organization profile is invalid.' using errcode = 'P0201';
  end if;
  if v_subtype not in ('company', 'organization') then
    raise exception 'Choose Company or Organization.' using errcode = 'P0204';
  end if;
  if char_length(coalesce(p_profile->>'organization_type', '')) > 120
     or char_length(coalesce(p_profile->>'description', '')) > 2000
     or char_length(coalesce(p_profile->>'contact_email', '')) > 254
     or char_length(coalesce(p_profile->>'contact_phone', '')) > 30
     or char_length(coalesce(p_profile->>'representative_position', '')) > 100 then
    raise exception 'Provider organization profile details are too long.'
      using errcode = 'P0204';
  end if;

  insert into public.provider_company_profiles as saved_profile (
    user_id,
    category_slug,
    entity_subtype,
    organization_type,
    description,
    contact_email,
    contact_phone,
    representative_position
  )
  select
    v_user,
    p_category_slug,
    v_subtype,
    nullif(btrim(p_profile->>'organization_type'), ''),
    nullif(btrim(p_profile->>'description'), ''),
    nullif(btrim(p_profile->>'contact_email'), ''),
    nullif(btrim(p_profile->>'contact_phone'), ''),
    nullif(btrim(p_profile->>'representative_position'), '')
  where exists (
    select 1 from public.provider_category_profiles pcp
    where pcp.user_id = v_user
      and pcp.category_slug = p_category_slug
      and pcp.provider_type = 'company'
  )
  on conflict (user_id, category_slug) do update
  set entity_subtype = excluded.entity_subtype,
      organization_type = case when p_profile ? 'organization_type'
        then excluded.organization_type else saved_profile.organization_type end,
      description = case when p_profile ? 'description'
        then excluded.description else saved_profile.description end,
      contact_email = case when p_profile ? 'contact_email'
        then excluded.contact_email else saved_profile.contact_email end,
      contact_phone = case when p_profile ? 'contact_phone'
        then excluded.contact_phone else saved_profile.contact_phone end,
      representative_position = case when p_profile ? 'representative_position'
        then excluded.representative_position
        else saved_profile.representative_position end,
      updated_at = now();

  if not found then
    raise exception 'Save your provider services before updating this profile.'
      using errcode = 'P0202';
  end if;
end;
$$;

revoke all on function public.save_provider_company_profile_extension(text, jsonb)
  from public, anon;
grant execute on function public.save_provider_company_profile_extension(text, jsonb)
  to authenticated;

commit;
