-- Fix provider capability declaration trigger blocking initial capability save
-- when a capability has provider_verification_required = true, and separate its
-- error code (P0221) from the evidence upload rate limit code (P0213).
-- Preserves role_qualifications.is_required_proof and need_capabilities.verification_policy
-- so exclusive/proof-gated roles stay marked as needing proof until verified.
-- Safe to rerun in the Supabase SQL editor.

begin;

create or replace function private.trg_enforce_provider_capability_identity()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_category_slug text;
  v_check jsonb;
  v_missing text[];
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

  -- Declaring a capability creates the provider_capabilities row before
  -- credential/qualification evidence can be attached and verified, so
  -- provider_verification_required must not block initial declaration.
  select coalesce(array_agg(req), array[]::text[])
  into v_missing
  from jsonb_array_elements_text(
    coalesce(v_check->'missing_requirements', '[]'::jsonb)
  ) as req
  where req <> 'provider_verification_required';

  if coalesce(array_length(v_missing, 1), 0) > 0 then
    raise exception 'Cannot declare provider capability: %', v_missing[1]
      using errcode = 'P0221';
  end if;

  return new;
end;
$$;

revoke all on function private.trg_enforce_provider_capability_identity()
  from public, anon, authenticated;

commit;
