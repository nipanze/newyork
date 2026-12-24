begin;

-- Add scheduled_deletion_at column for 7-day removal countdown before
-- permanently deleting provider capability/category records.
alter table public.provider_capabilities
  add column if not exists scheduled_deletion_at timestamptz;

create index if not exists idx_provider_capabilities_scheduled_deletion
  on public.provider_capabilities (scheduled_deletion_at)
  where scheduled_deletion_at is not null;

-- Schedule removal with a grace-period countdown (default 7 days).
create or replace function public.schedule_provider_capability_removal(
  p_capability_id uuid,
  p_grace_days integer default 7
)
returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_pc public.provider_capabilities%rowtype;
  v_days integer := greatest(coalesce(p_grace_days, 7), 1);
  v_delete_at timestamptz := now() + make_interval(days => v_days);
  v_meta jsonb;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;

  select * into v_pc
  from public.provider_capabilities
  where id = p_capability_id and user_id = v_user
  for update;

  if not found then
    raise exception 'Provider service was not found.' using errcode = 'P0002';
  end if;

  v_meta := coalesce(v_pc.metadata, '{}'::jsonb)
    || jsonb_build_object(
      'is_paused', true,
      'deletion_requested_at', now(),
      'scheduled_deletion_at', v_delete_at
    );

  update public.provider_capabilities
  set scheduled_deletion_at = v_delete_at,
      metadata = v_meta,
      updated_at = now()
  where id = p_capability_id;

  insert into public.provider_activation_history (
    user_id, provider_capability_id, action, reason, performed_by
  ) values (
    v_user, p_capability_id, 'deactivated',
    format('scheduled_removal_%s_days', v_days), v_user
  );

  return jsonb_build_object(
    'id', p_capability_id,
    'scheduled_deletion_at', v_delete_at,
    'grace_days', v_days
  );
end;
$$;
revoke all on function public.schedule_provider_capability_removal(uuid, integer)
  from public, anon;
grant execute on function public.schedule_provider_capability_removal(uuid, integer)
  to authenticated;

-- Cancel a pending scheduled removal countdown and restore availability.
create or replace function public.cancel_provider_capability_removal(
  p_capability_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_pc public.provider_capabilities%rowtype;
  v_meta jsonb;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;

  select * into v_pc
  from public.provider_capabilities
  where id = p_capability_id and user_id = v_user
  for update;

  if not found then
    raise exception 'Provider service was not found.' using errcode = 'P0002';
  end if;

  v_meta := (coalesce(v_pc.metadata, '{}'::jsonb)
    - 'deletion_requested_at'
    - 'scheduled_deletion_at')
    || jsonb_build_object('is_paused', false);

  update public.provider_capabilities
  set scheduled_deletion_at = null,
      metadata = v_meta,
      updated_at = now()
  where id = p_capability_id;

  insert into public.provider_activation_history (
    user_id, provider_capability_id, action, reason, performed_by
  ) values (
    v_user, p_capability_id, 'restored', 'cancelled_scheduled_removal', v_user
  );

  return jsonb_build_object(
    'id', p_capability_id,
    'scheduled_deletion_at', null
  );
end;
$$;
revoke all on function public.cancel_provider_capability_removal(uuid)
  from public, anon;
grant execute on function public.cancel_provider_capability_removal(uuid)
  to authenticated;

-- Purge capabilities whose removal countdown has elapsed.
-- Category point unlocks in provider_category_activations remain untouched.
create or replace function private.purge_expired_provider_capability_removals()
returns integer
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_deleted integer := 0;
  v_row record;
begin
  for v_row in
    select id
    from public.provider_capabilities
    where scheduled_deletion_at is not null
      and scheduled_deletion_at <= now()
  loop
    begin
      delete from public.provider_capabilities where id = v_row.id;
      v_deleted := v_deleted + 1;
    exception when foreign_key_violation then
      -- Preserve rows still referenced by loan_products; keep them paused.
      update public.provider_capabilities
      set is_active = false,
          activation_status = 'suspended',
          deactivated_at = coalesce(deactivated_at, now()),
          deactivation_reason = 'scheduled_removal_referenced'
      where id = v_row.id;
    end;
  end loop;
  return v_deleted;
end;
$$;
revoke all on function private.purge_expired_provider_capability_removals()
  from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;
