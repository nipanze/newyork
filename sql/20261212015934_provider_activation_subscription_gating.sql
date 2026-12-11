-- Production provider capability activation and subscription-aware offer gating.
-- Apply once after the existing provider, verification, and subscription patches.

begin;

alter table public.provider_capabilities
  add column if not exists activation_status text not null default 'inactive',
  add column if not exists activated_at timestamptz,
  add column if not exists deactivated_at timestamptz,
  add column if not exists deactivation_reason text,
  add column if not exists suspended_at timestamptz,
  add column if not exists suspended_by uuid references auth.users(id),
  add column if not exists activation_updated_at timestamptz not null default now();

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'provider_capabilities_activation_status_check'
      and conrelid = 'public.provider_capabilities'::regclass
  ) then
    alter table public.provider_capabilities
      add constraint provider_capabilities_activation_status_check
      check (activation_status in (
        'draft','verification_required','pending_verification','verified',
        'subscription_required','ready','active','suspended','inactive','expired'
      ));
  end if;
end $$;

create table if not exists public.provider_activation_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  provider_capability_id uuid not null references public.provider_capabilities(id) on delete cascade,
  action text not null check (action in ('activated','deactivated','suspended','restored','expired','renewed')),
  reason text,
  performed_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

alter table public.provider_activation_history enable row level security;
drop policy if exists provider_activation_history_owner_select on public.provider_activation_history;
create policy provider_activation_history_owner_select
  on public.provider_activation_history for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

create or replace function private.active_provider_plan(p_user_id uuid)
returns text language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select s.plan::text
    from public.subscriptions s
    where s.user_id = p_user_id
      and s.status = 'active'
      and (s.expires_at is null or s.expires_at > now())
    order by s.created_at desc
    limit 1
  ), 'free');
$$;
revoke all on function private.active_provider_plan(uuid) from public;
grant execute on function private.active_provider_plan(uuid) to authenticated, anon;

create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_policy text;
  v_type text;
  v_missing text[] := '{}';
  v_plan text;
begin
  select pc.* into v_pc
  from public.provider_capabilities pc
  where pc.id = p_capability_id;
  if not found then return jsonb_build_object('missing', jsonb_build_array('capability')); end if;

  select nc.category_slug, nc.verification_policy
    into v_category, v_policy
  from public.need_capabilities nc
  where nc.slug = v_pc.capability_slug;

  select coalesce(v_pc.identity_type, pcp.provider_type, 'individual')
    into v_type
  from public.provider_category_profiles pcp
  where pcp.user_id = v_pc.user_id and pcp.category_slug = v_category;

  v_type := coalesce(v_type, v_pc.identity_type, 'individual');
  v_plan := private.active_provider_plan(v_pc.user_id);

  if v_pc.activation_status = 'suspended'
    or coalesce(v_pc.metadata->>'is_suspended', 'false') = 'true'
  then
    return jsonb_build_object('missing', jsonb_build_array('suspended'), 'status', 'suspended');
  end if;

  if not exists (
    select 1 from public.kyc_verifications k
    where k.user_id = v_pc.user_id and k.status = 'approved'
  ) then v_missing := array_append(v_missing, 'identity_verification'); end if;

  if v_type = 'company' then
    if not exists (
      select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_registration' and s.status = 'approved'
    ) or not exists (
      select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_licence' and s.status = 'approved'
    ) then v_missing := array_append(v_missing, 'company_verification'); end if;
  end if;

  if v_policy = 'required_proof'
    and not private.provider_capability_is_eligible(v_pc.id)
  then
    v_missing := array_append(v_missing, 'capability_verification');
  end if;

  if v_type = 'company' then
    if v_plan <> 'pro' then v_missing := array_append(v_missing, 'pro_subscription'); end if;
  elsif v_plan not in ('lender', 'provider') then
    v_missing := array_append(v_missing, 'provider_subscription');
  end if;

  if coalesce(v_pc.metadata->>'is_paused', 'false') = 'true'
  then v_missing := array_append(v_missing, 'suspended'); end if;

  return jsonb_build_object(
    'status',
      case
        when cardinality(v_missing) = 0 then 'ready'
        when 'suspended' = any(v_missing) then 'suspended'
        when 'identity_verification' = any(v_missing)
          or 'company_verification' = any(v_missing)
          or 'capability_verification' = any(v_missing) then 'verification_required'
        else 'subscription_required'
      end,
    'missing', to_jsonb(v_missing),
    'provider_type', v_type,
    'active_plan', v_plan
  );
end;
$$;
revoke all on function private.provider_activation_missing(uuid) from public;
grant execute on function private.provider_activation_missing(uuid) to authenticated, anon;

create or replace function public.get_provider_activation_status(p_capability_id uuid)
returns jsonb language sql stable security definer
set search_path = public, private, pg_temp
as $$
  select private.provider_activation_missing(p_capability_id)
  where exists (
    select 1 from public.provider_capabilities pc
    where pc.id = p_capability_id and pc.user_id = auth.uid()
  );
$$;
revoke all on function public.get_provider_activation_status(uuid) from public, anon;
grant execute on function public.get_provider_activation_status(uuid) to authenticated;

create or replace function public.activate_provider_capability(p_capability_id uuid)
returns jsonb language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_status jsonb;
  v_missing jsonb;
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Not authenticated' using errcode = '42501'; end if;
  if not exists (
    select 1 from public.provider_capabilities pc
    where pc.id = p_capability_id and pc.user_id = v_user
  ) then raise exception 'Capability not found' using errcode = 'P0002'; end if;
  if exists (
    select 1 from public.provider_capabilities pc
    where pc.id = p_capability_id
      and (pc.activation_status = 'suspended'
        or coalesce(pc.metadata->>'is_suspended', 'false') = 'true')
  ) then raise exception 'Administrator suspension prevents activation' using errcode = 'P0215'; end if;

  v_status := private.provider_activation_missing(p_capability_id);
  v_missing := v_status->'missing';
  if jsonb_array_length(v_missing) > 0 then
    raise exception 'Provider activation requirements are missing: %', v_missing::text
      using errcode = 'P0215';
  end if;

  update public.provider_capabilities pc
  set is_active = true,
      activation_status = 'active',
      activated_at = now(),
      deactivated_at = null,
      deactivation_reason = null,
      activation_updated_at = now()
  where pc.id = p_capability_id and pc.user_id = v_user;

  insert into public.provider_activation_history(
    user_id, provider_capability_id, action, reason, performed_by
  ) values (v_user, p_capability_id, 'activated', 'requirements_satisfied', v_user);

  return jsonb_build_object('status', 'active');
end;
$$;
revoke all on function public.activate_provider_capability(uuid) from public, anon;
grant execute on function public.activate_provider_capability(uuid) to authenticated;

create or replace function public.admin_set_provider_capability_suspension(
  p_capability_id uuid,
  p_suspended boolean,
  p_reason text default null
) returns jsonb language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid;
begin
  if not private.is_admin() then
    raise exception 'Administrator privileges required' using errcode = '42501';
  end if;
  select pc.user_id into v_user
  from public.provider_capabilities pc
  where pc.id = p_capability_id;
  if v_user is null then raise exception 'Capability not found' using errcode = 'P0002'; end if;

  update public.provider_capabilities pc
  set is_active = case when p_suspended then false else pc.is_active end,
      activation_status = case when p_suspended then 'suspended' else 'inactive' end,
      suspended_at = case when p_suspended then now() else null end,
      suspended_by = case when p_suspended then auth.uid() else null end,
      deactivated_at = case when p_suspended then now() else pc.deactivated_at end,
      deactivation_reason = case when p_suspended then coalesce(p_reason, 'administrator_suspension') else pc.deactivation_reason end,
      activation_updated_at = now()
  where pc.id = p_capability_id;

  insert into public.provider_activation_history(
    user_id, provider_capability_id, action, reason, performed_by
  ) values (
    v_user, p_capability_id,
    case when p_suspended then 'suspended' else 'restored' end,
    p_reason, auth.uid()
  );
  return jsonb_build_object(
    'status', case when p_suspended then 'suspended' else 'inactive' end
  );
end;
$$;
revoke all on function public.admin_set_provider_capability_suspension(uuid, boolean, text) from public, anon;
grant execute on function public.admin_set_provider_capability_suspension(uuid, boolean, text) to authenticated;

-- Owners may change evidence metadata, but never activation approval fields.
create or replace function private.guard_provider_activation_fields()
returns trigger language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if not private.is_admin()
    and (
      new.is_active is distinct from old.is_active
      or new.activation_status is distinct from old.activation_status
      or new.activated_at is distinct from old.activated_at
      or new.deactivated_at is distinct from old.deactivated_at
      or new.deactivation_reason is distinct from old.deactivation_reason
      or new.suspended_at is distinct from old.suspended_at
      or new.suspended_by is distinct from old.suspended_by
    )
  then
    raise exception 'Activation and suspension fields are administrator/server controlled'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists trg_guard_provider_activation_fields on public.provider_capabilities;
create trigger trg_guard_provider_activation_fields
  before update on public.provider_capabilities
  for each row execute function private.guard_provider_activation_fields();

create or replace function private.enforce_subscription_activation_lifecycle()
returns trigger language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid;
  v_reason text;
begin
  v_user := case
    when tg_op = 'DELETE' then old.user_id
    else coalesce(new.user_id, old.user_id)
  end;
  if v_user is null then
    if tg_op = 'DELETE' then return old; else return new; end if;
  end if;

  if tg_op = 'DELETE'
    or not (coalesce(new.status::text, '') = 'active'
      and (new.expires_at is null or new.expires_at > now()))
  then
    v_reason := 'subscription_expired';
  else
    v_reason := null;
  end if;

  if v_reason is not null then
    update public.provider_capabilities pc
    set is_active = false,
        activation_status = 'expired',
        deactivated_at = now(),
        deactivation_reason = v_reason,
        activation_updated_at = now()
    where pc.user_id = v_user
      and pc.activation_status <> 'suspended';

    insert into public.provider_activation_history(
      user_id, provider_capability_id, action, reason, performed_by
    )
    select v_user, pc.id, 'expired', v_reason, null
    from public.provider_capabilities pc
    where pc.user_id = v_user
      and pc.activation_status = 'expired';
  end if;
  if tg_op = 'DELETE' then return old; else return new; end if;
end;
$$;
drop trigger if exists trg_subscription_activation_lifecycle on public.subscriptions;
create trigger trg_subscription_activation_lifecycle
  after insert or update or delete on public.subscriptions
  for each row execute function private.enforce_subscription_activation_lifecycle();

create or replace function private.validate_active_provider_need_offer()
returns trigger language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_need public.needs_requests%rowtype;
  v_status jsonb;
  v_missing jsonb;
  v_capability_id uuid;
begin
  select * into v_need
  from public.needs_requests
  where request_id = new.need_id;
  if not found then raise exception 'Need request not found' using errcode = 'P0201'; end if;
  if v_need.status <> 'active'
    or (v_need.expires_at is not null and v_need.expires_at <= now())
  then raise exception 'Cannot offer on inactive or expired need request' using errcode = 'P0202'; end if;
  if v_need.requester_id = new.offer_maker_id
  then raise exception 'Cannot make an offer on your own need request' using errcode = 'P0205'; end if;

  if exists (
    select 1 from public.user_blocks ub
    where ((ub.blocker_id = new.offer_maker_id and ub.blocked_id = v_need.requester_id)
       or (ub.blocker_id = v_need.requester_id and ub.blocked_id = new.offer_maker_id))
  ) then raise exception 'Blocked users cannot make offers' using errcode = 'P0207'; end if;

  if not exists (
    select 1 from public.kyc_verifications k
    where k.user_id = new.offer_maker_id and k.status = 'approved'
  ) then raise exception 'Approved central identity verification is required' using errcode = 'P0208'; end if;

  if not exists (
    select 1
    from public.provider_capabilities pc
    join public.need_capabilities nc on nc.slug = pc.capability_slug
    where pc.user_id = new.offer_maker_id
      and pc.is_active = true
      and pc.activation_status = 'active'
      and coalesce(pc.metadata->>'is_paused', 'false') <> 'true'
      and pc.activation_status <> 'suspended'
      and (
        (v_need.capability_slug is not null and pc.capability_slug = v_need.capability_slug)
        or (v_need.capability_slug is null and nc.category_slug = v_need.category_slug)
      )
  ) then raise exception 'An activated matching provider capability is required' using errcode = 'P0215'; end if;

  select pc.id into v_capability_id
  from public.provider_capabilities pc
  join public.need_capabilities nc on nc.slug = pc.capability_slug
  where pc.user_id = new.offer_maker_id
    and pc.is_active = true
    and pc.activation_status = 'active'
    and coalesce(pc.metadata->>'is_paused', 'false') <> 'true'
    and (
      (v_need.capability_slug is not null and pc.capability_slug = v_need.capability_slug)
      or (v_need.capability_slug is null and nc.category_slug = v_need.category_slug)
    )
  order by pc.created_at desc
  limit 1;

  v_status := private.provider_activation_missing(v_capability_id);
  v_missing := v_status->'missing';
  if jsonb_array_length(v_missing) > 0 then
    raise exception 'Provider offer eligibility expired: %', v_missing::text
      using errcode = 'P0215';
  end if;

  new.terms_locked_at := now();
  return new;
end;
$$;
drop trigger if exists trg_validate_active_provider_need_offer on public.need_offers;
create trigger trg_validate_active_provider_need_offer
  before insert on public.need_offers
  for each row execute function private.validate_active_provider_need_offer();

-- Category/offer-interest distinction is enforced by the request lifecycle:
-- only needs_requests.status='active' and not expired can reach this trigger.
notify pgrst, 'reload schema';
commit;
