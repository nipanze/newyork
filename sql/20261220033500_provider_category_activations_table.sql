begin;

-- Dedicated category activation ledger, stored separately from
-- provider_capabilities and verification records.
create table if not exists public.provider_category_activations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category_slug text not null references public.need_categories(slug) on delete cascade,
  identity_type text not null check (identity_type in ('individual', 'company')),
  tier text not null check (tier in ('A', 'B', 'C')),
  points_cost integer not null check (points_cost >= 0),
  activated_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint provider_category_activations_unique_unlock
    unique (user_id, category_slug, identity_type)
);

create index if not exists idx_provider_category_activations_user_identity
  on public.provider_category_activations (user_id, identity_type);

alter table public.provider_category_activations enable row level security;

drop policy if exists provider_category_activations_owner_select
  on public.provider_category_activations;
create policy provider_category_activations_owner_select
  on public.provider_category_activations
  for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

revoke all on public.provider_category_activations from anon, authenticated;
grant select on public.provider_category_activations to authenticated;

-- Backfill permanent category activations from existing capability activation evidence.
insert into public.provider_category_activations (
  user_id,
  category_slug,
  identity_type,
  tier,
  points_cost,
  activated_at
)
select
  unlocked.user_id,
  unlocked.category_slug,
  unlocked.identity_type,
  unlocked.tier,
  coalesce((cfg.tier_costs ->> unlocked.tier)::integer, 0) as points_cost,
  unlocked.unlocked_at
from (
  select
    pc.user_id,
    n.category_slug,
    coalesce(pc.identity_type, cp.provider_type, 'individual') as identity_type,
    upper(coalesce(c.verification_tier, 'B')) as tier,
    min(coalesce(pc.activated_at, h.created_at, now())) as unlocked_at
  from public.provider_capabilities pc
  join public.need_capabilities n on n.slug = pc.capability_slug
  join public.need_categories c on c.slug = n.category_slug
  left join public.provider_category_profiles cp
    on cp.user_id = pc.user_id and cp.category_slug = n.category_slug
  left join public.provider_activation_history h
    on h.provider_capability_id = pc.id
   and h.action in ('activated', 'restored', 'renewed')
  where (pc.activated_at is not null
     or pc.activation_status = 'active'
     or h.id is not null)
    and n.capability_type = 'service'
  group by
    pc.user_id,
    n.category_slug,
    coalesce(pc.identity_type, cp.provider_type, 'individual'),
    upper(coalesce(c.verification_tier, 'B'))
) unlocked
cross join public.provider_activation_policy cfg
where cfg.singleton
  and unlocked.identity_type in ('individual', 'company')
  and unlocked.tier in ('A', 'B', 'C')
on conflict (user_id, category_slug, identity_type) do nothing;

-- Authoritative sum of used points from the dedicated category activations table.
create or replace function private.provider_unlocked_points(
  p_user_id uuid,
  p_identity_type text
) returns integer
language sql stable security definer
set search_path = public, private, pg_temp
as $$
  select coalesce(sum(pca.points_cost), 0)::integer
  from public.provider_category_activations pca
  where pca.user_id = p_user_id
    and pca.identity_type = p_identity_type;
$$;
revoke all on function private.provider_unlocked_points(uuid, text)
  from public, anon, authenticated;

-- Read-only RPC for the client to inspect permanently unlocked categories.
create or replace function public.get_provider_category_activations()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', pca.id,
        'category_slug', pca.category_slug,
        'identity_type', pca.identity_type,
        'tier', pca.tier,
        'points_cost', pca.points_cost,
        'activated_at', pca.activated_at
      )
      order by pca.activated_at asc, pca.category_slug asc
    ),
    '[]'::jsonb
  )
  from public.provider_category_activations pca
  where pca.user_id = auth.uid();
$$;
revoke all on function public.get_provider_category_activations() from public, anon;
grant execute on function public.get_provider_category_activations() to authenticated;

-- Update eligibility check to consult provider_category_activations.
create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_capability_type text;
  v_verification_policy text;
  v_identity text;
  v_plan text;
  v_cfg public.provider_activation_policy%rowtype;
  v_missing text[] := '{}';
  v_allowance integer;
  v_used integer;
  v_tier text;
  v_cost integer;
  v_unlocked boolean;
  v_check jsonb;
  v_country text;
begin
  select * into v_pc from public.provider_capabilities where id = p_capability_id;
  if not found then
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability'));
  end if;

  select n.category_slug, n.verification_policy, n.capability_type
    into v_category, v_verification_policy, v_capability_type
  from public.need_capabilities n
  where n.slug = v_pc.capability_slug and n.is_active;
  if v_category is null then
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability_unavailable'));
  end if;

  select coalesce(v_pc.identity_type, cp.provider_type, 'individual')
    into v_identity
  from public.provider_category_profiles cp
  where cp.user_id = v_pc.user_id and cp.category_slug = v_category;
  v_identity := coalesce(v_identity, v_pc.identity_type, 'individual');

  select * into v_cfg from public.provider_activation_policy where singleton;
  v_plan := private.active_provider_plan(v_pc.user_id);
  v_allowance := case when v_identity = 'company'
    then v_cfg.company_allowance else v_cfg.individual_allowance end;

  if v_pc.activation_status = 'suspended'
     or coalesce(v_pc.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_pc.metadata->>'is_paused', 'false') = 'true' then
    v_missing := array_append(v_missing, 'suspended');
  end if;

  if not exists (
    select 1 from public.kyc_verifications k
    where k.user_id = v_pc.user_id and k.status = 'approved'
      and (k.expires_at is null or k.expires_at > now())
  ) then
    v_missing := array_append(v_missing, 'identity_verification');
  end if;

  if v_identity = 'company' and (
    not exists (
      select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_registration' and s.status = 'approved'
    ) or not exists (
      select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_licence' and s.status = 'approved'
    )
  ) then
    v_missing := array_append(v_missing, 'company_verification');
  end if;

  if v_verification_policy = 'required_proof'
     and not private.provider_capability_evidence_is_approved(v_pc.id) then
    v_missing := array_append(v_missing, 'capability_verification');
  end if;

  if v_plan is distinct from (
    case when v_identity = 'company' then v_cfg.company_plan else v_cfg.individual_plan end
  ) then
    v_missing := array_append(v_missing,
      case when v_identity = 'company' then 'pro_subscription' else 'provider_subscription' end);
  end if;

  if not private.category_plan_is_allowed(v_category, v_plan) then
    v_missing := array_append(v_missing, 'category_plan_not_allowed');
  end if;

  v_check := private.check_verification_requirement(
    v_pc.user_id, 'need_offer', v_category, v_pc.capability_slug
  );
  if not coalesce((v_check->>'allowed')::boolean, false) then
    v_missing := v_missing || array(
      select jsonb_array_elements_text(coalesce(v_check->'missing_requirements', '[]'::jsonb))
    );
  end if;

  select p.country into v_country from public.profiles p where p.id = v_pc.user_id;
  v_check := private.check_country_verification_requirements(
    v_pc.user_id, v_country, v_category, v_pc.capability_slug, v_identity
  );
  if not coalesce((v_check->>'allowed')::boolean, false) then
    v_missing := v_missing || array(
      select jsonb_array_elements_text(coalesce(v_check->'missing', '[]'::jsonb))
    );
  end if;

  v_used := private.provider_unlocked_points(v_pc.user_id, v_identity);
  select upper(coalesce(c.verification_tier, 'B'))
    into v_tier
  from public.need_capabilities n
  join public.need_categories c on c.slug = n.category_slug
  where n.slug = v_pc.capability_slug;
  v_cost := coalesce((v_cfg.tier_costs->>v_tier)::integer, 0);

  select exists (
    select 1
    from public.provider_category_activations pca
    where pca.user_id = v_pc.user_id
      and pca.category_slug = v_category
      and pca.identity_type = v_identity
  ) into v_unlocked;
  if v_capability_type <> 'service' then
    v_unlocked := true;
  end if;

  if v_capability_type = 'service'
     and not v_unlocked
     and (v_cost <= 0 or v_used + v_cost > v_allowance) then
    v_missing := array_append(v_missing, 'activation_allowance_exceeded');
  end if;

  if exists (
    select 1 from public.provider_activation_restrictions r
    where r.category_slug = v_category and r.restricted
  ) then
    v_missing := array_append(v_missing, 'category_restricted');
  end if;

  return jsonb_build_object(
    'status', case when cardinality(v_missing) = 0 then 'ready' else 'ineligible' end,
    'missing', to_jsonb(v_missing),
    'provider_type', v_identity,
    'active_plan', v_plan,
    'required_plan', case when v_identity = 'company' then v_cfg.company_plan else v_cfg.individual_plan end
  );
end;
$$;
revoke all on function private.provider_activation_missing(uuid)
  from public, anon, authenticated;

-- Record first-time category activation in provider_category_activations transactionally.
create or replace function public.activate_provider_capability(p_capability_id uuid)
returns jsonb language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_capability_type text;
  v_tier text;
  v_identity text;
  v_cost integer;
  v_allowance integer;
  v_used integer;
  v_unlocked boolean;
  v_cfg public.provider_activation_policy%rowtype;
  v_missing jsonb;
begin
  if v_user is null then
    raise exception 'Authentication is required to activate a provider service.' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 846201));
  select * into v_pc
  from public.provider_capabilities
  where id = p_capability_id and user_id = v_user
  for update;
  if not found then
    raise exception 'Registered provider service was not found.' using errcode = 'P0002';
  end if;

  select n.category_slug, n.capability_type, upper(coalesce(c.verification_tier, 'B'))
    into v_category, v_capability_type, v_tier
  from public.need_capabilities n
  join public.need_categories c on c.slug = n.category_slug
  where n.slug = v_pc.capability_slug and n.is_active and c.is_active;
  if v_category is null then
    raise exception 'This provider service is not available for activation.' using errcode = 'P0215';
  end if;

  select cp.provider_type into v_identity
  from public.provider_category_profiles cp
  where cp.user_id = v_user and cp.category_slug = v_category
  for update;
  if v_identity is null
     or (v_pc.identity_type is not null and v_pc.identity_type is distinct from v_identity) then
    raise exception 'Switch to this service category identity before activating it.' using errcode = 'P0216';
  end if;

  if not private.category_is_enabled_for_country(
    v_category, (select p.country from public.profiles p where p.id = v_user)
  ) then
    raise exception 'This category is unavailable in your market.' using errcode = 'P0215';
  end if;

  select * into v_cfg from public.provider_activation_policy where singleton;
  v_allowance := case when v_identity = 'company'
    then v_cfg.company_allowance else v_cfg.individual_allowance end;
  v_used := private.provider_unlocked_points(v_user, v_identity);

  select exists (
    select 1
    from public.provider_category_activations pca
    where pca.user_id = v_user
      and pca.category_slug = v_category
      and pca.identity_type = v_identity
  ) into v_unlocked;
  if v_capability_type <> 'service' then
    v_unlocked := true;
  end if;
  v_cost := case when v_unlocked then 0
    else coalesce((v_cfg.tier_costs->>v_tier)::integer, 0) end;

  if not v_unlocked and v_cost <= 0 then
    raise exception 'Activation cost is not configured for this category tier.' using errcode = 'P0215';
  end if;
  if not v_unlocked and v_used + v_cost > v_allowance then
    raise exception 'Activation exceeds the % point allowance by % point(s).',
      v_allowance, v_used + v_cost - v_allowance
      using errcode = 'P0215',
        detail = jsonb_build_object(
          'used_points', v_used,
          'requested_points', v_cost,
          'allowance', v_allowance,
          'additional_points_needed', v_used + v_cost - v_allowance
        )::text;
  end if;

  v_missing := private.provider_activation_missing(p_capability_id)->'missing';
  if jsonb_array_length(v_missing) > 0 then
    raise exception 'Provider activation is not eligible: %', v_missing::text using errcode = 'P0215';
  end if;

  if not v_unlocked then
    insert into public.provider_category_activations (
      user_id,
      category_slug,
      identity_type,
      tier,
      points_cost,
      activated_at
    ) values (
      v_user,
      v_category,
      v_identity,
      v_tier,
      v_cost,
      now()
    )
    on conflict (user_id, category_slug, identity_type) do nothing;
  end if;

  update public.provider_capabilities
  set is_active = true,
      activation_status = 'active',
      activated_at = coalesce(activated_at, now()),
      identity_type = v_identity,
      deactivated_at = null,
      deactivation_reason = null,
      activation_updated_at = now()
  where id = p_capability_id;

  insert into public.provider_activation_history(
    user_id, provider_capability_id, action, reason, performed_by
  ) values (
    v_user, p_capability_id, 'activated',
    case when v_unlocked then 'reactivate_existing_category_unlock'
      else 'first_category_unlock' end,
    v_user
  );

  return jsonb_build_object(
    'status', 'active',
    'used_points', v_used + v_cost,
    'allowance', v_allowance,
    'remaining_points', greatest(v_allowance - v_used - v_cost, 0),
    'activation_cost', v_cost
  );
end;
$$;
revoke all on function public.activate_provider_capability(uuid) from public, anon;
grant execute on function public.activate_provider_capability(uuid) to authenticated;

create or replace function public.get_provider_activation_status(p_capability_id uuid)
returns jsonb language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_capability_type text;
  v_tier text;
  v_identity text;
  v_cfg public.provider_activation_policy%rowtype;
  v_used integer;
  v_cost integer;
  v_allowance integer;
  v_base jsonb;
  v_plan text;
  v_missing jsonb;
  v_points_needed integer;
  v_unlocked boolean;
begin
  select * into v_pc
  from public.provider_capabilities
  where id = p_capability_id and user_id = auth.uid();
  if not found then return null; end if;

  select n.category_slug, n.capability_type, upper(coalesce(c.verification_tier, 'B'))
    into v_category, v_capability_type, v_tier
  from public.need_capabilities n
  join public.need_categories c on c.slug = n.category_slug
  where n.slug = v_pc.capability_slug;

  select coalesce(v_pc.identity_type, cp.provider_type, 'individual')
    into v_identity
  from public.provider_category_profiles cp
  where cp.user_id = v_pc.user_id and cp.category_slug = v_category;
  v_identity := coalesce(v_identity, v_pc.identity_type, 'individual');

  select * into v_cfg from public.provider_activation_policy where singleton;
  v_allowance := case when v_identity = 'company'
    then v_cfg.company_allowance else v_cfg.individual_allowance end;
  v_plan := private.active_provider_plan(v_pc.user_id);
  v_used := private.provider_unlocked_points(v_pc.user_id, v_identity);

  select exists (
    select 1
    from public.provider_category_activations pca
    where pca.user_id = v_pc.user_id
      and pca.category_slug = v_category
      and pca.identity_type = v_identity
  ) into v_unlocked;
  if v_capability_type <> 'service' then
    v_unlocked := true;
  end if;
  v_cost := case when v_unlocked then 0
    else coalesce((v_cfg.tier_costs->>v_tier)::integer, 0) end;
  v_points_needed := greatest(v_used + v_cost - v_allowance, 0);

  v_base := private.provider_activation_missing(p_capability_id);
  select coalesce(jsonb_agg(m.value), '[]'::jsonb)
    into v_missing
  from jsonb_array_elements_text(v_base->'missing') m(value);

  return v_base || jsonb_build_object(
    'status', case
      when v_missing ? 'suspended' then 'suspended'
      when v_missing ? 'identity_verification'
        or v_missing ? 'company_verification'
        or v_missing ? 'capability_verification' then 'verification_required'
      when v_missing ? 'provider_subscription'
        or v_missing ? 'pro_subscription'
        or v_missing ? 'category_plan_not_allowed' then 'subscription_required'
      when v_missing ? 'activation_allowance_exceeded' then 'activation_limit_reached'
      when v_missing ? 'category_restricted' then 'restricted'
      else 'ready'
    end,
    'missing', v_missing,
    'active_plan', v_plan,
    'required_plan', case when v_identity = 'company'
      then v_cfg.company_plan else v_cfg.individual_plan end,
    'category_tier', v_tier,
    'activation_cost', v_cost,
    'used_points', v_used,
    'allowance', v_allowance,
    'remaining_points', greatest(v_allowance - v_used, 0),
    'additional_points_needed', v_points_needed,
    'permanently_unlocked', v_unlocked,
    'restricted', exists (
      select 1 from public.provider_activation_restrictions r
      where r.category_slug = v_category and r.restricted
    )
  );
end;
$$;
revoke all on function public.get_provider_activation_status(uuid) from public, anon;
grant execute on function public.get_provider_activation_status(uuid) to authenticated;

-- Keep auto-activation for no-proof services aligned with provider_category_activations.
create or replace function private.auto_activate_no_proof_provider_services(p_user_id uuid)
returns void language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_status jsonb;
  v_cfg public.provider_activation_policy%rowtype;
  v_category text;
  v_capability_type text;
  v_tier text;
  v_identity text;
  v_cost integer;
  v_allowance integer;
  v_used integer;
  v_unlocked boolean;
begin
  if p_user_id is null then return; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text, 846201));
  select * into v_cfg from public.provider_activation_policy where singleton;

  for v_pc in
    select pc.*
    from public.provider_capabilities pc
    join public.need_capabilities n on n.slug = pc.capability_slug
    where pc.user_id = p_user_id
      and pc.identity_type is not null
      and pc.activation_status = 'inactive'
      and pc.activated_at is null
      and n.capability_type = 'service'
      and coalesce(n.verification_policy, 'none') <> 'required_proof'
    order by pc.created_at, pc.id
    for update of pc
  loop
    v_status := private.provider_activation_missing(v_pc.id);
    select n.category_slug, upper(coalesce(c.verification_tier, 'B'))
      into v_category, v_tier
    from public.need_capabilities n
    join public.need_categories c on c.slug = n.category_slug
    where n.slug = v_pc.capability_slug;

    v_identity := v_pc.identity_type;
    v_used := private.provider_unlocked_points(p_user_id, v_identity);
    v_allowance := case when v_identity = 'company'
      then v_cfg.company_allowance else v_cfg.individual_allowance end;

    select exists (
      select 1
      from public.provider_category_activations pca
      where pca.user_id = p_user_id
        and pca.category_slug = v_category
        and pca.identity_type = v_identity
    ) into v_unlocked;

    v_cost := case when v_unlocked then 0
      else coalesce((v_cfg.tier_costs->>v_tier)::integer, 0) end;

    if coalesce(v_status->'missing', '[]'::jsonb) = '[]'::jsonb
       and (v_unlocked or (v_cost > 0 and v_used + v_cost <= v_allowance)) then
      if not v_unlocked then
        insert into public.provider_category_activations (
          user_id,
          category_slug,
          identity_type,
          tier,
          points_cost,
          activated_at
        ) values (
          p_user_id,
          v_category,
          v_identity,
          v_tier,
          v_cost,
          now()
        )
        on conflict (user_id, category_slug, identity_type) do nothing;
      end if;

      update public.provider_capabilities
      set is_active = true,
          activation_status = 'active',
          activated_at = coalesce(activated_at, now()),
          deactivated_at = null,
          deactivation_reason = null,
          activation_updated_at = now()
      where id = v_pc.id;

      insert into public.provider_activation_history(
        user_id, provider_capability_id, action, reason, performed_by
      ) values (
        p_user_id, v_pc.id, 'activated',
        case when v_unlocked then 'automatic_existing_category_unlock'
          else 'automatic_first_category_unlock' end,
        null
      );
    end if;
  end loop;
end;
$$;
revoke all on function private.auto_activate_no_proof_provider_services(uuid)
  from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;
