begin;

alter table public.provider_capabilities
  add column if not exists user_hidden boolean not null default false,
  add column if not exists hidden_previous_is_active boolean;

create index if not exists provider_capabilities_user_hidden_idx
  on public.provider_capabilities(user_id, user_hidden)
  where user_hidden;

-- Convert outstanding countdown removals into reversible hidden records.
update public.provider_capabilities
set user_hidden = true,
    hidden_previous_is_active = is_active,
    is_active = false,
    scheduled_deletion_at = null,
    metadata = coalesce(metadata, '{}'::jsonb)
      - 'deletion_requested_at'
      - 'scheduled_deletion_at',
    updated_at = now()
where scheduled_deletion_at is not null;

create or replace function private.guard_provider_category_visibility()
returns trigger
language plpgsql
security invoker
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is not null
     and not private.is_admin()
     and current_user not in ('postgres', 'service_role') then
    if tg_op = 'INSERT' and new.user_hidden then
      raise exception 'Category visibility is server controlled.'
        using errcode = '42501';
    elsif tg_op = 'UPDATE'
      and (new.user_hidden is distinct from old.user_hidden
        or new.hidden_previous_is_active is distinct from old.hidden_previous_is_active) then
      raise exception 'Category visibility is server controlled.'
        using errcode = '42501';
    end if;
  end if;

  if new.user_hidden then
    new.is_active := false;
  end if;
  return new;
end;
$$;
revoke all on function private.guard_provider_category_visibility()
  from public, anon, authenticated;

drop trigger if exists zz_guard_provider_category_visibility
  on public.provider_capabilities;
create trigger zz_guard_provider_category_visibility
  before insert or update on public.provider_capabilities
  for each row execute function private.guard_provider_category_visibility();

create or replace function public.hide_my_provider_category(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_hidden_count integer := 0;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_category_slug is null
     or p_identity_type is null
     or p_identity_type not in ('individual', 'company') then
    raise exception 'A valid provider identity is required.' using errcode = '22023';
  end if;
  if not exists (
    select 1
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    left join public.provider_category_profiles category_profile
      on category_profile.user_id = capability.user_id
     and category_profile.category_slug = selected.category_slug
    where capability.user_id = v_user
      and selected.category_slug = p_category_slug
      and coalesce(
        capability.identity_type,
        category_profile.provider_type,
        'individual'
      ) = p_identity_type
  ) then
    raise exception 'Registered provider category was not found.'
      using errcode = 'P0002';
  end if;

  with hidden as (
    update public.provider_capabilities capability
    set user_hidden = true,
        hidden_previous_is_active = capability.is_active,
        is_active = false,
        scheduled_deletion_at = null,
        metadata = coalesce(capability.metadata, '{}'::jsonb)
          - 'deletion_requested_at'
          - 'scheduled_deletion_at',
        updated_at = now()
    from public.need_capabilities selected
    left join public.provider_category_profiles category_profile
      on category_profile.user_id = v_user
     and category_profile.category_slug = selected.category_slug
    where selected.slug = capability.capability_slug
      and capability.user_id = v_user
      and selected.category_slug = p_category_slug
      and not capability.user_hidden
      and coalesce(
        capability.identity_type,
        category_profile.provider_type,
        'individual'
      ) = p_identity_type
    returning capability.id, capability.user_id
  )
  insert into public.provider_activation_history(
    user_id, provider_capability_id, action, reason, performed_by
  )
  select user_id, id, 'deactivated', 'user_hidden_category', v_user
  from hidden;
  get diagnostics v_hidden_count = row_count;

  return jsonb_build_object(
    'status', 'hidden',
    'category_slug', p_category_slug,
    'hidden_capabilities', v_hidden_count
  );
end;
$$;
revoke all on function public.hide_my_provider_category(text, text)
  from public, anon;
grant execute on function public.hide_my_provider_category(text, text)
  to authenticated;

create or replace function public.restore_my_provider_category(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_restored_count integer := 0;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_category_slug is null
     or p_identity_type is null
     or p_identity_type not in ('individual', 'company') then
    raise exception 'A valid provider identity is required.' using errcode = '22023';
  end if;
  if exists (
    select 1
    from public.provider_category_registrations registration
    where registration.user_id = v_user
      and registration.category_slug = p_category_slug
      and registration.identity_type = p_identity_type
      and registration.activation_status = 'suspended'
  ) or exists (
    select 1
    from public.provider_activation_restrictions restriction
    where restriction.category_slug = p_category_slug
      and restriction.restricted
  ) or exists (
    select 1
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    left join public.provider_category_profiles category_profile
      on category_profile.user_id = capability.user_id
     and category_profile.category_slug = selected.category_slug
    where capability.user_id = v_user
      and selected.category_slug = p_category_slug
      and coalesce(
        capability.identity_type,
        category_profile.provider_type,
        'individual'
      ) = p_identity_type
      and capability.user_hidden
      and (capability.activation_status = 'suspended'
        or capability.suspended_at is not null
        or coalesce(capability.metadata->>'is_suspended', 'false') = 'true')
  ) then
    raise exception 'This provider category is suspended and cannot be restored by the user.'
      using errcode = 'P0215';
  end if;

  if not exists (
    select 1
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    left join public.provider_category_profiles category_profile
      on category_profile.user_id = capability.user_id
     and category_profile.category_slug = selected.category_slug
    where capability.user_id = v_user
      and selected.category_slug = p_category_slug
      and coalesce(
        capability.identity_type,
        category_profile.provider_type,
        'individual'
      ) = p_identity_type
      and capability.user_hidden
  ) then
    raise exception 'This provider category is not hidden.'
      using errcode = 'P0002';
  end if;

  with restored as (
    update public.provider_capabilities capability
    set user_hidden = false,
        is_active = case
          when selected.capability_type = 'service' then
            coalesce(capability.hidden_previous_is_active, false)
              and capability.activation_status = 'active'
          else coalesce(capability.hidden_previous_is_active, false)
        end,
        hidden_previous_is_active = null,
        updated_at = now()
    from public.need_capabilities selected
    left join public.provider_category_profiles category_profile
      on category_profile.user_id = v_user
     and category_profile.category_slug = selected.category_slug
    where selected.slug = capability.capability_slug
      and capability.user_id = v_user
      and selected.category_slug = p_category_slug
      and capability.user_hidden
      and coalesce(
        capability.identity_type,
        category_profile.provider_type,
        'individual'
      ) = p_identity_type
    returning capability.id, capability.user_id
  )
  insert into public.provider_activation_history(
    user_id, provider_capability_id, action, reason, performed_by
  )
  select user_id, id, 'restored', 'user_restored_hidden_category', v_user
  from restored;
  get diagnostics v_restored_count = row_count;

  return jsonb_build_object(
    'status', 'restored',
    'category_slug', p_category_slug,
    'restored_capabilities', v_restored_count
  );
end;
$$;
revoke all on function public.restore_my_provider_category(text, text)
  from public, anon;
grant execute on function public.restore_my_provider_category(text, text)
  to authenticated;

-- Retire the legacy hard-delete worker: stale scheduled removals become hidden.
create or replace function private.purge_expired_provider_capability_removals()
returns integer
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_hidden_count integer := 0;
begin
  with hidden as (
    update public.provider_capabilities capability
    set user_hidden = true,
        hidden_previous_is_active = case
          when capability.user_hidden then capability.hidden_previous_is_active
          else capability.is_active
        end,
        is_active = false,
        scheduled_deletion_at = null,
        metadata = coalesce(capability.metadata, '{}'::jsonb)
          - 'deletion_requested_at'
          - 'scheduled_deletion_at',
        updated_at = now()
    where capability.scheduled_deletion_at is not null
      and capability.scheduled_deletion_at <= now()
    returning capability.id, capability.user_id, capability.user_hidden
  )
  insert into public.provider_activation_history(
    user_id, provider_capability_id, action, reason, performed_by
  )
  select user_id, id, 'deactivated', 'legacy_removal_soft_hidden', null
  from hidden;
  get diagnostics v_hidden_count = row_count;

  return v_hidden_count;
end;
$$;
revoke all on function private.purge_expired_provider_capability_removals()
  from public, anon, authenticated;

create or replace function private.auto_activate_no_proof_provider_services(
  p_user_id uuid
) returns void
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_capability public.provider_capabilities%rowtype;
  v_status jsonb;
begin
  if p_user_id is null then
    return;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text, 846201));
  for v_capability in
    select capability.*
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    where capability.user_id = p_user_id
      and not capability.user_hidden
      and capability.identity_type is not null
      and capability.activation_status = 'inactive'
      and capability.activated_at is null
      and selected.capability_type = 'service'
      and coalesce(selected.verification_policy, 'none') <> 'required_proof'
    order by capability.created_at, capability.id
    for update of capability
  loop
    v_status := private.provider_activation_missing(v_capability.id);
    if coalesce(v_status->'missing', '[]'::jsonb) = '[]'::jsonb then
      update public.provider_capabilities
      set is_active = true,
          activation_status = 'active',
          activated_at = now(),
          deactivated_at = null,
          deactivation_reason = null,
          activation_updated_at = now()
      where id = v_capability.id;
      insert into public.provider_activation_history(
        user_id, provider_capability_id, action, reason, performed_by
      ) values (
        p_user_id, v_capability.id, 'activated',
        'automatic_no_proof_category_activation', null
      );
    end if;
  end loop;
end;
$$;
revoke all on function private.auto_activate_no_proof_provider_services(uuid)
  from public, anon, authenticated;

commit;
