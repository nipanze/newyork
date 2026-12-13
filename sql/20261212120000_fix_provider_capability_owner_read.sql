-- Keep internal eligibility detail functions private while allowing the
-- provider_capabilities RLS policy to evaluate marketplace visibility.
create or replace function private.provider_capability_visible_to_current_user(
  p_capability_id uuid
) returns boolean
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
set row_security = off
as $$
declare
  v_user uuid := auth.uid();
  v_capability public.provider_capabilities%rowtype;
begin
  if v_user is null then return false; end if;
  select * into v_capability
  from public.provider_capabilities
  where id = p_capability_id;
  if not found then return false; end if;

  if v_capability.user_id = v_user or private.is_admin() then
    return true;
  end if;

  return v_capability.is_active
    and v_capability.activation_status = 'active'
    and coalesce(
      private.provider_activation_missing(v_capability.id)->'missing',
      '[]'::jsonb
    ) = '[]'::jsonb
    and private.provider_service_is_market_visible(
      v_capability.capability_slug,
      v_capability.user_id,
      v_user
    );
end;
$$;
revoke all on function private.provider_capability_visible_to_current_user(uuid)
  from public, anon;
grant execute on function private.provider_capability_visible_to_current_user(uuid)
  to authenticated;

drop policy if exists provider_capabilities_owner_or_eligible_select
  on public.provider_capabilities;
create policy provider_capabilities_owner_or_eligible_select
  on public.provider_capabilities
  for select to authenticated
  using (private.provider_capability_visible_to_current_user(id));

notify pgrst, 'reload schema';
